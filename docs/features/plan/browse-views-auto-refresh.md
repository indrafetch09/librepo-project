# Auto-Refresh Browse Views Plan

## Goal Description

Live published records (e.g. eprint `id=11`, `status=archive`) currently do not appear in `/view/year/`, `/view/type/`, `/view/creators/`, `/view/divisions/`, or `/view/study_programs/` until either `make views` is run manually or 24 hours elapse.

**Root Cause:** In [`perl_lib/EPrints/Update/Views.pm`](../../../perl_lib/EPrints/Update/Views.pm), EPrints caches every browse view menu and list on disk for **24 hours** (`max_menu_age` / `max_list_age = 24*60*60`) unless `var/views.timestamp` has a newer modification time than the cached `.page` file:

```perl
my $timestampfile = $repo->config( "variables_path" )."/views.timestamp";
if( -e $timestampfile )
{
    my $poketime = (stat( $timestampfile ))[9];
    $age = undef if( $target_timestamp < $poketime );
}
```

Currently, approving/publishing, editing, or retiring an item in the web UI does **not** touch `var/views.timestamp`, so stale `"Belum ada data"` (or outdated) browse pages continue to be served in both dev and production for up to 24 hours.

This change adds lightweight, additive EPrints dataset triggers in [`archives/libuym_archive/cfg/cfg.d/zz_mvp_views.pl`](../../../archives/libuym_archive/cfg/cfg.d/zz_mvp_views.pl) that poke `var/views.timestamp` (the exact mechanism used by `bin/epadmin refresh_views` and **Admin → System Tools → Regenerate Views**) whenever live archive items or subjects change.

---

## Architecture & Flow

```mermaid
flowchart LR
    ACT["Staff / System Action\n(Publish, Retire, Edit live item,\nor Edit subject tree)"] --> TRG["Additive Triggers in zz_mvp_views.pl\n(EP_TRIGGER_STATUS_CHANGE,\nEP_TRIGGER_AFTER_COMMIT,\nEP_TRIGGER_REMOVED)"]
    TRG -->|"Only if archive item\nor browse field changed"| POKE["Write var/views.timestamp\n(<1 ms, non-blocking)"]
    USER["Next Visitor opens\n/view/year/, /view/type/,\n/view/creators/, etc."] --> CHK["EPrints::Update::Views\nCompare .page mtime < views.timestamp"]
    POKE -.-> CHK
    CHK -->|"Stale -> rebuild on demand"| FRESH["Updated Browse Page\n(cached until next change)"]
```

### Why This Approach

- **Fast & safe inside web requests:** Writing a 1-line timestamp file takes `< 1 ms` (unlike running `bin/generate_views` synchronously during a request, which would block/timeout as the repository grows).
- **Additive triggers only:** Uses `$c->add_dataset_trigger(...)`, preserving any existing `$c->{eprint_status_change}` or flavour hooks.
- **No unnecessary cache churn:**
  - Ignores draft (`inbox`) and review (`buffer`) edits until an item enters or leaves `archive`.
  - For edits on already-live `archive` items, only pokes `views.timestamp` when at least one browse-relevant field actually changed (`date`, `type`, `divisions`, `study_program`, `subjects`, `creators_name`, `title`).
  - Also pokes `views.timestamp` when a subject node (`divisions`, `study_program`, `subjects`) is committed or removed via the Admin Subject Tree UI.
- **Works identically in dev and prod:** Lives under `archives/libuym_archive/cfg/cfg.d/` (bind-mounted in both `docker-compose.yml` and `docker-compose.prod.yml`; no Docker image rebuild required).

---

## Proposed Changes

### Modify [`archives/libuym_archive/cfg/cfg.d/zz_mvp_views.pl`](../../../archives/libuym_archive/cfg/cfg.d/zz_mvp_views.pl)

Append a helper sub and additive dataset triggers at the bottom of `zz_mvp_views.pl` to poke `var/views.timestamp` whenever:

1. An eprint changes status into or out of `archive` (`EP_TRIGGER_STATUS_CHANGE`).
2. A live (`archive`) eprint is updated and any browse-relevant field changed (`EP_TRIGGER_AFTER_COMMIT`).
3. A live (`archive`) eprint is permanently deleted (`EP_TRIGGER_REMOVED`).
4. A `subject` record is added/edited or removed via the Admin Subject Tree UI (`EP_TRIGGER_AFTER_COMMIT`, `EP_TRIGGER_REMOVED`).

```perl
# Automatically invalidate cached browse views when live archive items or
# subject labels change, so new deposits appear on the next page load instead
# of waiting for the 24-hour view cache to expire.
{
	my %BROWSE_FIELDS = map { $_ => 1 } qw(
		date
		type
		divisions
		study_program
		subjects
		creators_name
		title
	);

	my $poke_views = sub {
		my( $repo ) = @_;
		my $file = $repo->config( "variables_path" ) . "/views.timestamp";
		if( open( my $fh, ">", $file ) )
		{
			print {$fh} "This file last poked at: " . EPrints::Time::human_time() . "\n";
			close $fh;
		}
		else
		{
			$repo->log( "Could not update $file: $!" );
		}
	};

	$c->add_dataset_trigger( "eprint", EPrints::Const::EP_TRIGGER_STATUS_CHANGE, sub {
		my( %args ) = @_;
		my $old = $args{old_status} // "";
		my $new = $args{new_status} // "";
		return unless $old eq "archive" || $new eq "archive";
		$poke_views->( $args{repository} );
	}, priority => 100 );

	$c->add_dataset_trigger( "eprint", EPrints::Const::EP_TRIGGER_AFTER_COMMIT, sub {
		my( %args ) = @_;
		my $eprint = $args{dataobj} or return;
		return unless ( $eprint->value( "eprint_status" ) // "" ) eq "archive";
		my $changed = $args{changed} || {};
		return unless grep { $BROWSE_FIELDS{$_} } keys %$changed;
		$poke_views->( $args{repository} );
	}, priority => 100 );

	$c->add_dataset_trigger( "eprint", EPrints::Const::EP_TRIGGER_REMOVED, sub {
		my( %args ) = @_;
		my $eprint = $args{dataobj} or return;
		return unless ( $eprint->value( "eprint_status" ) // "" ) eq "archive";
		$poke_views->( $args{repository} );
	}, priority => 100 );

	$c->add_dataset_trigger( "subject", EPrints::Const::EP_TRIGGER_AFTER_COMMIT, sub {
		my( %args ) = @_;
		$poke_views->( $args{repository} );
	}, priority => 100 );

	$c->add_dataset_trigger( "subject", EPrints::Const::EP_TRIGGER_REMOVED, sub {
		my( %args ) = @_;
		$poke_views->( $args{repository} );
	}, priority => 100 );
}
```

---

## Verification Plan

### Automated / CLI Verification (Dev Container)

1. **Syntax & repository sanity check:**
   ```bash
   make reload && make restart && make wait && make test
   ```
   Verify `bin/epadmin test libuym_archive` outputs `Everything seems OK.` with zero Perl warnings in `/var/log/apache2/error.log`.
2. **Regenerate views & verify live records appear on all populated browse views:**
   ```bash
   make views
   ```
   Verify via `curl`:
   - `/view/year/` lists published years (e.g. `2025`)
   - `/view/type/` lists published types (e.g. `Tugas Akhir`)
   - `/view/creators/` lists published authors
   - `/view/divisions/` lists published faculties
   - `/view/study_programs/` lists published study programs
   - _(Note: `/view/subjects/` only lists items that have `subjects` / Kategori Subjek assigned.)_
3. **Trigger verification (without mutating live records permanently):**
   - Confirm `var/views.timestamp` mtime advances when a live archive eprint triggers `EP_TRIGGER_STATUS_CHANGE` or a browse-field `EP_TRIGGER_AFTER_COMMIT`, and does **not** advance for a draft (`inbox`) edit.
   - Confirm that after `views.timestamp` is poked, requesting `/view/year/` over HTTP regenerates `html/en/view/year/index.page` automatically.

### Production Rollout Steps

After pushing and pulling on the production server:

```bash
git pull && make ENV=prod reload && make ENV=prod restart && make ENV=prod wait && make ENV=prod views && make ENV=prod test
```

Then approve or edit any test item in the web UI and refresh `/view/year/`, `/view/type/`, and `/view/creators/` — the update should appear immediately without running `make ENV=prod views`.
