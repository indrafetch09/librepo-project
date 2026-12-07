# Editing backend logic

This guide is for changing **how the repository behaves**, not just how it
looks: validation rules, publication hooks, custom staff pages, access checks
and debugging. It assumes the Docker stack from this repository is running
(`make up`) and that you have read the file map in `readme.md`.

The short version:

> Prefer configuration and archive plugins over editing `perl_lib/`.
> Use `make reload` for configuration, `make restart` for Perl code.

## 1. Configuration vs code

EPrints has two layers, and most "backend" changes belong in the first one.

| Layer | Examples | Where | Apply with |
| --- | --- | --- | --- |
| Configuration | metadata fields, workflows, citations, phrases, validation callbacks, status hooks, access rules | `archives/<id>/cfg/` | `make reload` / `make update` |
| Plugins | a new staff screen, import/export format, search or storage backend | `archives/<id>/cfg/plugins/` | `make reload`, then `make restart` if the class was already loaded |
| Core Perl | changing how EPrints itself works for every repository | `perl_lib/EPrints/` | `make restart` |

Configuration is data: it is re-read on every reload and is meant to be
committed (keep real secrets out of it). Core Perl is the application: it is
shared by all repositories and is replaced when you upgrade EPrints.

### Request flow

A staff page request goes roughly like this:

```text
Apache + mod_perl
  └─ cgi/users/home
      └─ EPrints::ScreenProcessor
          └─ EPrints::Plugin::Screen::<name>   ← the page
              ├─ can_be_viewed / allow_*       ← permissions
              ├─ action_*                      ← form actions
              └─ render                        ← HTML
                  └─ EPrints::DataSet / EPrints::DataObj::EPrint
                      └─ database + indexer
```

A record change goes through `EPrint`, `DataSet`, validation, `commit`, the
indexer, and any configured triggers. That is why hooks such as
`EP_TRIGGER_VALIDATE_FIELD` and `EP_TRIGGER_STATUS_CHANGE` are useful: they let
you run code at those points without forking the core.

## 2. Where the code lives

Paths are relative to the repository root on the host and `/opt/eprints3` in the
container.

| Path | What it is | Reload behaviour |
| --- | --- | --- |
| `perl_lib/EPrints/` | EPrints core | `make restart` |
| `perl_lib/EPrints/Plugin/Screen/` | built-in screens | `make restart` |
| `lib/cfg.d/` | global default configuration | `make reload` |
| `lib/lang/`, `lib/templates/`, `lib/static/` | global phrases, templates, assets | `make reload` / `make static` |
| `flavours/pub_lib/cfg.d/` | the `pub` flavour defaults | `make reload` |
| `flavours/pub_lib/plugins/` | flavour plugins (import/export, etc.) | `make restart` |
| `archives/<id>/cfg/cfg.d/` | **your repository configuration** | `make reload` |
| `archives/<id>/cfg/plugins/EPrints/Plugin/...` | **your repository plugins** | `make reload`, `make restart` for changed code |
| `archives/<id>/cfg/workflows/` | deposit/edit stages and required fields | `make reload` |
| `archives/<id>/cfg/citations/` | record display | `make reload` + `make citations` |
| `archives/<id>/cfg/lang/en/phrases/` | UI text and labels | `make reload` |
| `archives/<id>/documents/`, `html/`, `var/`, `cgi/` | uploads, generated pages, index, generated CGI | never edit |
| `cfg/` | generated Apache configuration | never edit; `make apache` |

### Load order and precedence

For `cfg.d` files, EPrints merges directories **by filename**, then sorts the
filenames and loads them. Later directories win when two files have the same
name:

```text
lib/cfg.d  →  flavours/<flavour>/cfg.d  →  archives/<id>/cfg/cfg.d
```

That is why archive overrides in this project use the `zz_` prefix: they sort
last and win. A file named `views.pl` in the archive would be replaced by
`flavours/pub_lib/cfg.d/views.pl`.

Plugins are loaded in this order:

```text
perl_lib/EPrints/Plugin
lib/plugins                  (extension/bazaar plugins, disabled by default)
flavours/<flavour>/plugins
archives/<id>/cfg/plugins    (highest priority)
```

An archive plugin can register a plugin with the same ID as a core plugin, and
the archive registration wins. To replace the **code**, give your class a new
package name and point the old ID at it with `plugin_alias_map` (section 4.5);
a same-named `.pm` in the archive may not be recompiled if the core class is
already loaded. Perl modules are compiled once per Apache process, so
**editing an already-loaded module always needs `make restart`**, not just
`make reload`.

### Single-callback gotcha

Some configuration entries are a single coderef, not a list:

```perl
$c->{validate_eprint}      = sub { ... };
$c->{validate_field}       = sub { ... };
$c->{validate_document}    = sub { ... };
$c->{can_request_view_document} = sub { ... };
$c->{can_user_view_document}    = sub { ... };
$c->{eprint_status_change} = sub { ... };
```

If your archive file sets one of these, it **replaces** the version from
`lib/cfg.d` or the flavour. Either copy the original logic into your version, or
wrap the previous coderef (see the validation example below). For additive
behaviour, prefer the trigger APIs:

```perl
$c->add_trigger( EP_TRIGGER_VALIDATE_FIELD, sub { ... } );
$c->add_dataset_trigger( "eprint", EP_TRIGGER_STATUS_CHANGE, sub { ... } );
```

## 3. Choosing the right hook

| I want to... | Use |
| --- | --- |
| Add a metadata field, label or browse view | `cfg.d` + workflow + phrases (see `readme.md`) |
| Make a field required only for some item types | workflow XML conditions, or `validate_eprint` |
| Check one field's value | `EP_TRIGGER_VALIDATE_FIELD` |
| Check a combination of fields or the whole record | `$c->{validate_eprint}` |
| Validate an uploaded file | `$c->{validate_document}` |
| Log, notify or update something when a record is published | `EP_TRIGGER_STATUS_CHANGE` or `$c->{eprint_status_change}` |
| Add a staff report or admin page | a `Screen` plugin in `cfg/plugins/` |
| Change an import/export format | an `Import`/`Export` plugin |
| Change who can download a file | document `security` + `date_embargo`, or the security callbacks |
| Change how the core stores or indexes data | core patch in `perl_lib/` (last resort) |

## 4. Recipes

The examples below are written for the archive in this repository,
`libuym_archive`. Replace it with your archive ID if you create another one.
Put archive files in `archives/libuym_archive/cfg/` and keep the `zz_` prefix
for `cfg.d` overrides.

### 4.1 Validate a single field (additive)

`EP_TRIGGER_VALIDATE_FIELD` runs for every field and receives a `problems`
array reference. Push a DOM fragment onto it to reject the value. This example
checks that `date` starts with a plausible four-digit year.

Create `archives/libuym_archive/cfg/cfg.d/zz_mvp_validate_field.pl`:

```perl
$c->add_trigger( EP_TRIGGER_VALIDATE_FIELD, sub {
    my( %args ) = @_;

    my $field = $args{field};
    my $value = $args{value};
    my $repo  = $args{repository};

    return if $field->get_name ne "date";
    return if !EPrints::Utils::is_set( $value );

    my ($year) = $value =~ /^(\d{4})/;
    return if defined $year && $year >= 1900 && $year <= 2100;

    push @{$args{problems}},
        $repo->html_phrase( "validate:invalid_year" );
}, priority => 100 );
```

Add the phrase to
`archives/libuym_archive/cfg/lang/en/phrases/local.xml`:

```xml
<epp:phrase id="validate:invalid_year">Tahun harus 4 digit dan berada antara 1900 dan 2100.</epp:phrase>
```

Apply it:

```bash
make reload
```

This is additive: it does not replace the core URL, name or e-mail checks.

### 4.2 Validate the whole record

For rules that involve several fields, use `$c->{validate_eprint}`. Because the
`pub` flavour already defines it, wrap the previous coderef instead of
replacing it. Create
`archives/libuym_archive/cfg/cfg.d/zz_mvp_validate.pl`:

```perl
my $previous_validate_eprint = $c->{validate_eprint};

$c->{validate_eprint} = sub {
    my( $eprint, $session, $for_archive ) = @_;

    # Keep the flavour's rules (creators or editors, etc.).
    my @problems = defined $previous_validate_eprint
        ? $previous_validate_eprint->( @_ )
        : ();

    my $repo = $session->get_repository;
    my $xml  = $repo->xml;

    if( $eprint->get_value( "type" ) eq "thesis"
        && !$eprint->is_set( "advisor" ) )
    {
        my $fieldname = $xml->create_element(
            "span", class => "ep_problem_field:advisor" );

        push @problems, $repo->html_phrase(
            "validate:thesis_needs_advisor",
            fieldname => $fieldname,
        );
    }

    return @problems;
};
```

Phrase:

```xml
<epp:phrase id="validate:thesis_needs_advisor">Isi <epc:pin name="fieldname"/> untuk karya berjenis skripsi/tesis/disertasi.</epp:phrase>
```

`validate_eprint` receives the eprint, the session/repository and a
`for_archive` flag. Return a list of DOM problem fragments; an empty list means
the record is valid.

### 4.3 React to a status change

Use a dataset trigger so you do not replace anything. This logs every move into
the public archive:

```perl
$c->add_dataset_trigger( "eprint", EP_TRIGGER_STATUS_CHANGE, sub {
    my( %args ) = @_;

    my $eprint = $args{dataobj};
    my $repo   = $args{repository};
    my $old    = $args{old_status};
    my $new    = $args{new_status};

    return unless $new eq "archive" && $old ne "archive";

    $repo->log( "eprint " . $eprint->get_id . " published" );
}, priority => 100 );
```

The same place is a good home for an audit table write, an e-mail notification,
or a call to an external service. Keep it fast: it runs inside the request that
publishes the record. If it can fail or take a long time, queue the work for the
indexer or a separate script instead.

`$repo->log(...)` goes to the Apache error log. To send mail, look at
`perl_lib/EPrints/Email.pm` and the existing mail code in
`perl_lib/EPrints/DataObj/EPrint.pm`.

### 4.4 Add a staff screen

A screen is a plugin under `cfg/plugins/EPrints/Plugin/Screen/`. The class name
and file path must match: `EPrints::Plugin::Screen::Report` lives in
`EPrints/Plugin/Screen/Report.pm`.

Create
`archives/libuym_archive/cfg/plugins/EPrints/Plugin/Screen/Report.pm`:

```perl
package EPrints::Plugin::Screen::Report;

use EPrints::Plugin::Screen;

our @ISA = ( 'EPrints::Plugin::Screen' );

use strict;

sub new
{
    my( $class, %params ) = @_;

    my $self = $class->SUPER::new( %params );

    # Put a link in the top toolbar. Position controls the order.
    $self->{appears} = [
        {
            place    => "key_tools",
            position => 500,
        },
    ];

    return $self;
}

sub can_be_viewed
{
    my( $self ) = @_;

    # Granted by the editor/admin roles in lib/cfg.d/user_roles.pl.
    return $self->allow( "eprint/search/staff" );
}

sub render_title
{
    my( $self ) = @_;

    return $self->html_phrase( "title" );
}

sub render
{
    my( $self ) = @_;

    my $session = $self->{session};
    my $repo    = $session->get_repository;
    my $frag    = $session->make_doc_fragment;

    my $heading = $session->make_element( "h2" );
    $heading->appendChild( $self->html_phrase( "heading" ) );
    $frag->appendChild( $heading );

    my $table = $session->make_element( "table", class => "ep_table" );
    my $head  = $session->make_element( "tr" );

    foreach my $column ( qw( title date ) )
    {
        my $th = $session->make_element( "th" );
        $th->appendChild( $self->html_phrase( "column_$column" ) );
        $head->appendChild( $th );
    }
    $table->appendChild( $head );

    my $list = $repo->dataset( "archive" )->search(
        custom_order => "-date",
        limit        => 10,
    );

    $list->map( sub {
        my( $session, $dataset, $eprint ) = @_;

        my $row = $session->make_element( "tr" );

        my $td_title = $session->make_element( "td" );
        my $link = $session->render_link( $eprint->get_url );
        $link->appendChild( $eprint->render_value( "title" ) );
        $td_title->appendChild( $link );
        $row->appendChild( $td_title );

        my $td_date = $session->make_element( "td" );
        $td_date->appendChild( $eprint->render_value( "date" ) );
        $row->appendChild( $td_date );

        $table->appendChild( $row );
    } );

    $frag->appendChild( $table );

    return $frag;
}

1;
```

Add phrases to `local.xml`:

```xml
<epp:phrase id="Plugin/Screen/Report:title">Laporan Repositori</epp:phrase>
<epp:phrase id="Plugin/Screen/Report:heading">10 rekaman terbaru</epp:phrase>
<epp:phrase id="Plugin/Screen/Report:column_title">Judul</epp:phrase>
<epp:phrase id="Plugin/Screen/Report:column_date">Tahun</epp:phrase>
```

Apply and open it:

```bash
make reload
# http://localhost/cgi/users/home?screen=Report
```

If the page is blank, check `can_be_viewed`, the `appears` entry, and the
Apache error log. If you change the `.pm` after it has been loaded once, run
`make restart`.

#### Screens with actions

For a screen that changes data, add an action list in `new`:

```perl
$self->{actions} = [qw( save )];
```

Implement `allow_save` and `action_save`. Use `$self->render_form` in `render`
so the CSRF token and hidden screen fields are included. Do not hand-roll a
`<form>` for a staff action.

### 4.5 Override an existing plugin

The safest override is a plugin alias: keep the original plugin, point its ID at
your implementation, and hide the replacement from menus.

```perl
# Use our Export::LocalDC whenever something asks for Export::DC.
$c->{plugin_alias_map}->{"Export::DC"} = "Export::LocalDC";

# Don't show LocalDC as an extra export option.
$c->{plugin_alias_map}->{"Export::LocalDC"} = undef;
```

To disable a plugin or one of its actions:

```perl
$c->{plugins}->{"Screen::Items"}->{params}->{disable} = 1;
$c->{plugins}->{"Screen::Items"}->{actions}->{remove_col}->{disable} = 1;
```

To move a screen or action in a menu:

```perl
$c->{plugins}->{"Screen::Items"}->{appears}->{key_tools} = 200;
$c->{plugins}->{"Screen::Items"}->{actions}->{add_col}->{appears}->{key_tools} = 200;
```

See `flavours/pub_lib/cfg.d/plugins.pl` for the full set of options.

### 4.6 Access, restricted files and embargo

Document access is controlled by two document fields:

- `security`: `public`, `validuser` or `staffonly` (see
  `lib/namedsets/security`)
- `date_embargo`: a future date; while it is set, the document must not be
  `public`

The built-in policy lives in `lib/cfg.d/security.pl`:

- `$c->{can_request_view_document}( $doc, $apache_request )` returns `ALLOW`,
  `DENY` or `USER` (ask the visitor to log in)
- `$c->{can_user_view_document}( $doc, $user )` returns `ALLOW` or `DENY`

The embargo workflow in this project is:

1. staff set `security` to a non-public value and fill `date_embargo`;
2. `bin/lift_embargos` runs at boot and daily in the background;
3. when the date passes, it sets the document back to `public`;
4. `make embargo` runs the same script manually.

If you need a different rule (campus IP, a special role, a longer embargo),
copy the existing callbacks from `lib/cfg.d/security.pl` into an archive
`zz_security.pl`, keep the original logic, and add your branch. These are
single callbacks, so replacing them without copying the original policy can
open or close files unintentionally. Test with a real restricted document and
a logged-out browser.

### 4.7 Add an import or export format

Import/export plugins are ordinary plugins under
`cfg/plugins/EPrints/Plugin/Import/` or `.../Export/`. Start from a small core
example:

```text
perl_lib/EPrints/Plugin/Export/BibTeX.pm
perl_lib/EPrints/Plugin/Export/DC.pm
perl_lib/EPrints/Plugin/Import/BibTeX.pm
flavours/pub_lib/plugins/EPrints/Plugin/Export/
```

A minimal export plugin subclasses `EPrints::Plugin::Export`, sets `accept`,
`mimetype` and `suffix` in `new`, and implements `output_dataobj` (the base
class provides `output_list`). Register it by placing the file in the archive
plugin tree; no central registry is needed. Then `make reload` (and
`make restart` after code changes).

## 5. Patching core Perl

Use this only when a hook or plugin cannot express the change.

1. Change the smallest possible file under `perl_lib/EPrints/`.
2. Run `make restart`.
3. Run `make test` and exercise the affected page or script.
4. Record the patch in the commit message, and keep a short list of core
   patches in the repository (for example `docs/core-patches.md`).
5. Expect the patch to be overwritten by the next EPrints upgrade. Re-apply and
   re-test it, or upstream it.

There is a second mechanism, `site_lib/plugins`, which is prepended to Perl's
module search path and can override core modules without editing `perl_lib/`.
This Docker setup does **not** mount `site_lib/`, so you would need to add

```yaml
- ./site_lib:/opt/eprints3/site_lib
```

to `docker-compose.yml` and mirror the module path, for example
`site_lib/plugins/EPrints/DataObj/EPrint.pm`. Remember that `site_lib` overrides
apply to **every** repository served by the container. For a single-repository
installation, a small tracked patch in `perl_lib/` is often easier to reason
about.

Never patch generated files under `archives/<id>/html/`, `var/`, `cgi/` or the
root `cfg/` directory; they are rebuilt.

## 6. Debugging

### Logs

`make logs` follows the container's stdout/stderr, which includes the
entrypoint and Apache startup. Runtime EPrints errors go to the Apache error
log:

```bash
docker compose exec app tail -f /var/log/apache2/error.log
```

Add temporary logging from Perl with:

```perl
$repo->log( "my debug message: " . $value );
```

`warn` and die messages also end up in the error log. Remove debug logging
before committing.

### Sanity check

```bash
make test
```

This runs `epadmin test` for the archive and catches many configuration and
database problems.

### Syntax-check a plugin

```bash
docker compose exec app su eprints -c \
  'cd /opt/eprints3 && perl -Iperl_lib -c \
   archives/libuym_archive/cfg/plugins/EPrints/Plugin/Screen/Report.pm'
```

### Run a one-off Perl snippet

This loads the real repository configuration and database, which is useful for
checking a dataset, a field or a callback:

```bash
docker compose exec -T app su eprints -c \
  'cd /opt/eprints3 && perl -Iperl_lib -Iflavours/pub_lib/plugins -MEPrints' <<'PERL'
my $eprints = EPrints->new;
my $repo = $eprints->repository("libuym_archive");

print "eprints: ", $repo->dataset("eprint")->count($repo), "\n";
print "subjects: ", $repo->dataset("subject")->count($repo), "\n";
PERL
```

The snippet runs outside a web request, so there are no CGI parameters and no
logged-in user. Do not use it to test permissions.

### Developer mode

```bash
make dev-on    # reload config on every request
make dev-off   # turn it off again
```

Developer mode reloads configuration and regenerates abstracts on demand. It
does **not** reload Perl modules, and it is not for production.

### Common symptoms

| Symptom | Check |
| --- | --- |
| New screen is not in the menu | `can_be_viewed`, `appears`, plugin path/package name, error log |
| Page is blank or 500 | Apache error log, `perl -c`, `make test` |
| Config change has no effect | `make reload`; is the file name shadowed by a flavour file? use `zz_` |
| Perl change has no effect | `make restart`; mod_perl keeps modules loaded |
| New metadata field is missing | `make update`, then `make reload`; check the workflow includes it |
| Browse view is empty | `make views`; an empty repository warns and produces empty views |
| File still restricted after the embargo date | `make embargo`; check `date_embargo` and `security` |
| Plugin was loaded once, then edits are ignored | `make restart` (the class is already in `%INC`) |

## 7. Core code map

Useful starting points when you need to read the implementation:

| File | What it does |
| --- | --- |
| `perl_lib/EPrints.pm` | bootstrap, `@INC`, repository loading |
| `perl_lib/EPrints/Repository.pm` | configuration, datasets, plugins, logging, triggers |
| `perl_lib/EPrints/RepositoryConfig.pm` | `cfg.d` loading, `add_trigger`, `add_dataset_trigger` |
| `perl_lib/EPrints/DataSet.pm` | create/search/remove, dataset triggers |
| `perl_lib/EPrints/DataObj.pm` | base object, `commit`, `remove`, revisions |
| `perl_lib/EPrints/DataObj/EPrint.pm` | record behaviour, status changes, validation |
| `perl_lib/EPrints/DataObj/Document.pm` | files, security, embargo, thumbnails |
| `perl_lib/EPrints/DataObj/User.pm` | roles and privileges |
| `perl_lib/EPrints/MetaField.pm` | field types, validation, rendering |
| `perl_lib/EPrints/Plugin/Screen.pm` | base class for pages |
| `perl_lib/EPrints/ScreenProcessor.pm` | routes `?screen=...`, runs actions, builds menus |
| `perl_lib/EPrints/PluginFactory.pm` | discovers and loads plugins |
| `perl_lib/EPrints/Workflow.pm` | deposit/edit stages and validation |
| `perl_lib/EPrints/Citation.pm` | record display |
| `perl_lib/EPrints/Email.pm` | outgoing mail |
| `lib/cfg.d/*.pl` | global defaults and callbacks |
| `flavours/pub_lib/cfg.d/*.pl` | flavour defaults and callbacks |

The `.pm` files contain POD documentation near the top of each class; read that
before guessing at a method signature. `perl_lib/EPrints/Const.pm` documents the
available `EP_TRIGGER_*` constants and their parameters.

## 8. Safe workflow

1. Create a branch: `git switch -c feature/backend-change`.
2. Make the smallest change in `archives/<id>/cfg/` first. Only touch
   `perl_lib/` if configuration and plugins cannot do it.
3. Run `make test`.
4. Apply the right command (`make reload`, `make update`, `make restart`) and
   exercise the affected page or deposit flow in a browser.
5. Check the Apache error log for warnings.
6. Run `make backup` before any risky data change.
7. Review `git diff` and commit. Do not commit generated files or `backups/`.

For a configuration-only change, a typical cycle is:

```bash
# edit archives/libuym_archive/cfg/cfg.d/zz_*.pl
make test
make reload
# test in the browser
git diff
```

For a Perl change:

```bash
# edit perl_lib/... or archives/.../cfg/plugins/.../*.pm
docker compose exec app su eprints -c \
  'cd /opt/eprints3 && perl -Iperl_lib -c path/to/File.pm'
make restart
make test
# test in the browser, then check the error log
```

## 9. Related documentation

- `readme.md` — file map, metadata fields, workflow, access levels, Makefile
- `docs/install-via-docker.md` — how the container and first boot work
- `archives/libuym_archive/cfg/cfg.d/zz_mvp_fields.pl` — this repository's fields
- `archives/libuym_archive/cfg/workflows/eprint/default.xml` — deposit stages
- `archives/libuym_archive/cfg/lang/en/phrases/local.xml` — labels and messages
- `flavours/pub_lib/cfg.d/eprint_validate.pl` — the flavour's validation example
- `lib/cfg.d/security.pl` — document access policy and commented examples
