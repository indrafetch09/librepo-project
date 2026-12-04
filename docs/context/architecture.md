# architecture.md — librepo-project

## Summary

`librepo-project` is **EPrints 3.4.7** source plus a Docker Compose development/production-style stack. It is a Perl, server-rendered institutional repository with a `pub` flavour and an archive-specific customization layer for `libuym_archive`. There is no separate frontend application; EPrints builds XHTML in Perl and wraps it in a template. The database is MariaDB; uploaded files are stored in the archive; generated static output and caches are separate from tracked source.

## System context

```text
Browser
  │ HTTP port 80
  ▼
Apache + mod_perl (prefork) in `app`
  │ `EPrints::Apache::*`, `cgi/*`, `EPrints::ScreenProcessor`
  ▼
EPrints Perl application (`perl_lib/`, `lib/`, `flavours/pub_lib/`, `archives/<id>/cfg/`)
  ├─ MariaDB `db` (`ep_db` named volume)     ← records, users, subjects, caches
  ├─ `archives/<id>/documents/`              ← uploaded files (host bind mount)
  ├─ `archives/<id>/html/`, `var/`, `cgi/`   ← generated output/caches (host bind mount, not source)
  └─ indexer                                 ← search/index maintenance
```

Host live-edit mounts:

```text
./perl_lib  → /opt/eprints3/perl_lib
./flavours  → /opt/eprints3/flavours
./lib       → /opt/eprints3/lib
./archives  → /opt/eprints3/archives
./shared    → /var/shared
```

Database is **not** in `./archives`; records/files require both DB volume and archive files for backup/restore. `ep_db` is separate from host `./archives`.

## Source layout

| Path | Responsibility |
|---|---|
| `perl_lib/EPrints/` | EPrints core Perl; base `Repository`, `DataSet`, `DataObj`, `MetaField`, `PluginFactory`, `ScreenProcessor`, triggers, security, update scripts, vendored Perl deps under `perl_lib/`. |
| `perl_lib/EPrints/Plugin/Screen/` | Built-in staff/public screens; archive plugins can override. |
| `lib/` | Global defaults, phrases, templates, static assets, namedsets, security, plugins, themes. |
| `lib/cfg.d/` | Global default configuration (`*.pl`). |
| `flavours/pub_lib/` | `pub` flavour defaults, workflows, phrases, static pages, plugins. |
| `flavours/pub_lib/cfg.d/` | Flavour config, merged before archive config. |
| `archives/libuym_archive/cfg/` | **Real repository customization; tracked.** `cfg.d`, `workflows`, `citations`, `lang`, `templates`, `static`, `subjects`, `plugins`. |
| `archives/libuym_archive/cfg/cfg.d/zz_mvp_*.pl` | Current MVP field/render/view overrides; `zz_` sorts last. |
| `archives/libuym_archive/cfg/workflows/eprint/default.xml` | Current eprint deposit/edit workflow. |
| `archives/libuym_archive/cfg/templates/default.xml` | Archive page shell override. |
| `archives/libuym_archive/cfg/lang/en/phrases/` | UI labels/messages; merged by phrase id. |
| `archives/libuym_archive/cfg/lang/en/static/` | Static `.xpage` sources. |
| `archives/libuym_archive/cfg/static/` | Archive images/CSS/JS/static files. |
| `archives/libuym_archive/cfg/plugins/` | Archive-specific plugins; highest-priority plugin location. |
| `cgi/` | CGI entry points; root `cgi/` core, archive `cgi/` generated. |
| `bin/` | EPrints admin tools (`epadmin`, `generate_static`, `generate_views`, `import_subjects`, `lift_embargos`, indexer, etc.). |
| `tests/`, `testdata/` | Core test material; project sanity via `bin/epadmin test`. |
| `docs/` | Project-specific operating/frontend/backend docs and diagrams. |
| `Dockerfile`, `docker-compose.yml`, `entrypoint.sh` | Container image, services, first-boot/every-boot setup. |
| `Makefile` | Thin `docker compose exec` wrappers for common operations. |
| `shared/` | File exchange with container; `reset_admin_password.pl`; not for generated output. |
| `backups/` | Backup output; ignored. |

## Request flow

### Dynamic page

```text
Browser
  → Apache + mod_perl
  → `EPrints::Apache::Rewrite`
  → `cgi/users/home` / `cgi/users/...` / `cgi/search` / etc.
  → `EPrints::ScreenProcessor`
  → `EPrints::Plugin::Screen::*`
      ├─ permissions (`can_be_viewed`, `allow_*`)
      ├─ actions (`action_*`, CSRF-protected forms via `render_form`)
      └─ `render` → XHTML DOM
  → `cfg/templates/default.xml` pins: `title`, `head`, `page`, `pagetop`, `login_status`, ...
  → XHTML response
```

### Record change

```text
Screen action
  → `EPrints::DataSet` / `EPrints::DataObj::EPrint`
  → validation (`validate_eprint`, `validate_field`, `EP_TRIGGER_VALIDATE_FIELD`, ...)
  → `commit`
  → status changes (`EP_TRIGGER_STATUS_CHANGE`, `eprint_status_change`)
  → database + indexer
```

Publication requires moving status `inbox` → `buffer` → `archive`; editors/admins can publish, normal users cannot publish directly. `EPrints::DataObj::Document` handles uploaded files, thumbnails, `security`, `date_embargo`.

### Static page

```text
cfg/lang/en/static/index.xpage
  → `bin/generate_static` (`make static`)
  → `archives/<id>/html/en/index.html`
  → Apache serves generated file
```

CSS/JS are generated bundles, not request-time assembly. `make static` must be run after source changes.

## Configuration and precedence

### `cfg.d` loading

```text
lib/cfg.d
  → flavours/<flavour>/cfg.d
  → archives/<id>/cfg/cfg.d
```

- Merge by **filename**; later directory wins; files run in sorted filename order.
- Archive overrides use `zz_` (or exact same filename as flavour file) to sort/win last.
- A numeric-prefixed archive file can be shadowed by a flavour file with the same base name; use `zz_*`.
- `cfg.d` is Perl config (`*.pl`), not generated Apache root `cfg/`.
- Single-coderef settings such as `$c->{validate_eprint}`, `$c->{validate_field}`, `$c->{validate_document}`, `$c->{can_request_view_document}`, `$c->{can_user_view_document}`, `$c->{eprint_status_change}` replace earlier callbacks; copy original + add behavior or prefer additive triggers.
- Additive triggers are preferred for validation/publish hooks.

### Frontend merge rules

```text
lib/
  → flavours/pub_lib/
  → archives/<id>/cfg/
```

Same relative path, later directory wins. Exact merge unit differs:

| Type | Rule |
|---|---|
| `cfg.d` | by filename; sorted; later directory replaces file |
| phrases | by phrase `id`; later wins; archive `local.xml` etc. |
| templates | by filename/path; archive replaces `default.xml` |
| static pages | by static path; archive overrides flavour |
| CSS/JS bundle | concatenated in filename order; same-named file replaces; `zzz_` local sorts last |
| citations | by dataset name; later wins |
| plugins | later directory wins; archive highest; `plugin_alias_map` can alias/disable |

### Theme and CSS order

Page shell order matters. Current template emits project bundle first, then theme CSS/JS. Local `zzz_local.css` alone can lose to equal-specificity theme rules; raise specificity or add a last stylesheet link. Theme files can be overridden by copying into archive `cfg/static/...`. `make static` rebuilds bundles; browser hard-refresh may still be needed.

## Frontend architecture

- **Shell:** `cfg/templates/default.xml`; named pins; hard-coded navbar/footer currently in template; `#main` wrapper.
- **Per-page HTML:** Perl Screen plugins generate DOM; there is no per-page template for search/deposit/staff pages.
- **Text:** phrases; custom fields have no built-in English phrase and must not simply delete custom-field overrides.
- **CSS/JS:** generated `auto.css` / `auto.js`; local `zzz_local.css`; no build step; `make static`.
- **Static pages:** `.xpage` → generated `html/en/*.html`.
- **Generated output never edit:** `archives/<id>/html/`, `var/`, `documents/`, `cgi/`, repo-root `cfg/`, `backups/`.
- **Boundaries:** text/colour/layout → archive `cfg`; new markup → override Screen plugin; new page/route/export → plugin; never patch `lib/`, `flavours/`, `perl_lib/`, `cgi/` — copy/override in archive. Core patch only last resort.

## Backend architecture

- `EPrints::Repository` owns configuration, datasets, plugins, logging, triggers.
- `EPrints::RepositoryConfig` loads `cfg.d`, `add_trigger`, `add_dataset_trigger`.
- `EPrints::DataSet` create/search/remove; dataset triggers.
- `EPrints::DataObj::EPrint` record behavior, status, validation; `EPrints::DataObj::Document` files/security/embargo; `EPrints::DataObj::User` roles/privileges.
- `EPrints::MetaField` field types/validation/rendering.
- `EPrints::Workflow` deposit/edit stages/validation.
- `EPrints::Citation` record display.
- `EPrints::PluginFactory` plugin discovery/loading.
- `EPrints::Plugin::Screen` base class; `can_be_viewed`, `allow_*`, `action_*`, `render_form`, `render`.
- Perl modules are compiled once per Apache process; code changes need `make restart`.
- `mod_perl` is not thread-safe; Apache **prefork MPM** is required.
- Archive plugins live under `archives/<id>/cfg/plugins/EPrints/Plugin/...`; class name matches path.
- Core patching is a last resort; `site_lib/plugins` alternative is **not** mounted in this Docker setup.

## Workflow / validation / security architecture

### Workflow

`type` stage → `files` stage → `core` stage. `files` includes upload + document fields. `core` includes title, abstract, creators, `advisor`, `divisions`, `study_program`, `language`, publication details, `keywords`, etc. Thesis-specific fields are conditional on `type='thesis'`. See `default.xml` rather than inferring all type-specific rules.

### Validation

- Field-level: `EP_TRIGGER_VALIDATE_FIELD` additive trigger.
- Record-level: `$c->{validate_eprint}`; wrap previous callback; preserve flavour checks.
- Document: `$c->{validate_document}`.
- Status: `EP_TRIGGER_STATUS_CHANGE` / `EP_TRIGGER_STATUS_CHANGE_*`, `$c->{eprint_status_change}`; keep triggers fast or queue work.
- `make test` sanity-checks configuration/DB.

### Access / embargo

- `lib/cfg.d/security.pl` + `EPrints::DataObj::Document`.
- `can_request_view_document` → `ALLOW`/`DENY`/`USER`; `can_user_view_document` → `ALLOW`/`DENY`.
- `security=public|validuser|staffonly`; `date_embargo`.
- `bin/lift_embargos` lifts expired embargoes; `make embargo`.
- Preserve original security logic when adding custom rules; test logged-out/logged-in/editor access.

## Operations / rebuild model

```text
configuration-only change      → make reload
metadata field add/remove      → make update + make reload (+ make restart + make views)
subjects                       → make subjects + make reload + make views
Perl code change               → make restart (+ make test)
template/phrase/workflow       → make reload + make restart + make static as needed
static page / static assets    → make static
CSS/JS auto                    → make static + hard refresh
citations                      → make reload + make citations
summary pages                  → make reload + make abstracts
browse views                   → make views
host/port/aliases              → make apache
app/db lifecycle               → make up/down/restart/rebuild
backup                         → make backup
destructive DB reset           → make reset (asks; deletes volume)
```

- `make test` = `epadmin test <archive>`.
- `make reload` applies cfg/phrase/template/workflow changes.
- `make update` updates DB columns after metadata changes.
- `make restart` clears mod_perl in-memory modules/phrases.
- `make dev-on` reloads config every request; not production; doesn't reload Perl.
- `make reset` is destructive; archive config on host survives but DB records/uploads in DB are lost unless backed up.
- `make backup` dumps DB and tars `documents/` + `cfg/`.
- Container runs EPrints as `eprints`, uid/gid 1000; `epadmin` not as root.
- `EP_*` env defaults in `docker-compose.yml`; `.env` can override; don't commit secrets.
- `EP_HOSTNAME`, `EP_ARCHIVE`, `EP_DB_*`, `DB_ROOT_PASSWORD`, `EP_ADMIN_*`, `EP_ARCHIVE_NAME`, `EP_ORGANISATION_NAME`.
- Port mapping must remain `80:80` for login redirects/cookies; mapping e.g. `8080:80` breaks flow.
- `make apache` regenerates Apache config + restarts app.
- `OPENCODE`/AI tooling is not part of runtime architecture.

## Architecture decisions (documented rationale + evidence)

| Decision | Rationale / evidence |
|---|---|
| Use EPrints 3.4.7 source directly in Docker, no RPM | 3.4.7 has no el7 RPM; distribution source tarballs; install into `/opt/eprints3`; `docs/install-via-docker.md`. |
| Ubuntu 24.04 app image | official dependency guide; reproducible container. |
| Apache **prefork MPM** + mod_perl | mod_perl not thread-safe; prefork avoids `XML::LibXSLT` segfaults; same fix as 3.4.4 image. |
| Separate MariaDB 11.8 container + named volume | app/db separation; healthcheck; backup/restore requires DB + archive files. |
| Bind-mount `perl_lib`, `flavours`, `lib`, `archives`, `shared` | live editing; changes visible in container; host/guest uid 1000. |
| Automatic first boot; preserve archive config later | replace interactive `epadmin create pub`; idempotent-ish setup; `entrypoint.sh`. |
| `su eprints` for admin commands | `epadmin` refuses root; file ownership. |
| `make` wrappers | one command per task; thin `docker compose exec`; `ARCHIVE` override. |
| `pub` flavour + `apw` theme + archive overrides | minimal customization; `zz_` sorts last; tracked archive cfg. |
| Prefer configuration/archive plugins over core patch | EPrints upgrade safety; documented `docs/editing-backend.md`. |
| No frontend build / no client-side app | server-rendered XHTML; static generated once; Perl DOM; `docs/frontend-architecture.md`. |
| Generated output never tracked/edited | rebuilt by `make static`, `make views`, `make apache`, entrypoint. |
| `cfg.d` merge by filename + `zz_` | deterministic precedence; avoid accidental shadowing. |
| `zz_mvp_*` names | current MVP overrides sort last; `zzz_local.css` last in CSS bundle. |
| Additive triggers over replacing callbacks | preserve flavour validation/security; avoid accidentally opening files. |
| `make update` separate from `make reload` | schema changes vs config reload distinction. |
| `make restart` separate from `make reload` | mod_perl compiled modules in memory. |
| Cache-bust generated bundles by mtime | `auto_timestamp`; rebuild changes URL; standalone assets not automatically cache-busted. |
| `make reset` asks first; `make backup` exists | protect data; DB volume deletion destructive. |
| Port `80:80`, not `8080:80` | EPrints generates URLs from `$c->{port}` 80; redirects/cookies. |

## Boundaries and known traps

- **Archive vs core:** customize `archives/<id>/cfg`; don't edit `lib`, `flavours`, `perl_lib`, `cgi` unless core patch last resort.
- **Generated vs source:** never hand-edit `html/en`, `auto.css`, `auto.js`, `var`, `documents`, generated `cgi`, root `cfg`.
- **Root `cfg/` vs `archives/<id>/cfg/`:** root is generated Apache; site config is archive `cfg/`.
- **`cfg.d` vs `cfg/lang`:** config Perl vs phrases XML; labels in `local.xml`.
- **`.xpage` vs generated HTML:** edit `.xpage`, rebuild `make static`.
- **Phrase ids:** typo silently leaves old text; `:title`/`:desc` are part of id.
- **Single callbacks:** replace; preserve original.
- **`subjects` vs `divisions`:** fields read DB; import file source; reimport + reload + views.
- **Metadata changes:** `make update`, workflow/phrase/render updates, `make views`, `make restart`, `make static`, `make test`.
- **mod_perl:** restart after Perl changes.
- **CSS order:** local CSS loaded before theme; specificity.
- **mtime trap:** `make static` only updates auto bundle if source newer; `touch` or remove generated auto file; `99_uploadmethod_file_max_size.js` currently noted as harmless unbundled example.
- **Caches:** browser, mod_perl, static; hard refresh; `make reload`, `make restart`, `make static`.
- **Secrets/runtime data:** `.env`, `database.pl`, uploads, generated files not commit; `.gitignore`.
- **Current working tree:** pre-existing user modifications/untracked files exist; don't overwrite user work.
