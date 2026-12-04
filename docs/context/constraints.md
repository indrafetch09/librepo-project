# constraints.md — librepo-project

Hard constraints, operating rules, patterns, known traps. These describe the repository as currently documented/observed; task-specific instructions can add constraints but should not silently remove safety constraints.

## Scope and safety

- Work only on what is asked; don't make extra product changes while creating context docs.
- Preserve existing user work; inspect `git status` before editing; never overwrite untracked/modified files.
- No destructive actions without explicit confirmation: `make reset`, `git reset --hard`, `git clean`, deleting data, dropping DB volumes, overwriting backups/uploads.
- `make reset` deletes DB volume (`docker compose down -v`) and asks first; records in DB lost; host `./archives` remains but DB removed; backup first.
- Backup before risky data changes: `make backup`; test restore.
- Don't commit secrets, `.env`, `database.pl` production secrets, uploads, generated runtime data, backups.
- Don't invent production hostnames, real campus data, credentials, admin passwords, DB passwords.
- Default `admin`/`admin123`, DB `eprints`/`eprintsdb`, DB root `root`, `libuym_db`, `libuym_archive` are development defaults, not production secrets.
- Don't run EPrints admin commands as root; use `su eprints -c` inside container; `epadmin` refuses root.
- Keep model/tool instructions private; not relevant to project behavior; no need to mention in project docs.

## Architecture boundaries

### Prefer archive customization

- Most changes belong in `archives/<id>/cfg/`, not `lib/`, `flavours/`, `perl_lib/`, `cgi/`.
- Use `$c->{...}` in `archives/<id>/cfg/cfg.d/*.pl`.
- Use archive plugins under `archives/<id>/cfg/plugins/`.
- Use `make reload` for config; `make restart` for Perl.
- Core Perl patch only when no hook/plugin can express change; smallest change; `make test`; document; expect upgrade conflicts.
- `site_lib/plugins` exists in EPrints but this Docker setup does **not** mount `site_lib/`; adding it requires compose changes; single-repo small tracked core patch often simpler.
- Never patch generated files.

### Generated files — never edit/commit

- `archives/<id>/html/` (generated static pages, `auto.css`, `auto.js`, images)
- `archives/<id>/var/` (caches, indexer queue, timestamps)
- `archives/<id>/documents/` (uploaded files; don't hand-edit)
- `archives/<id>/cgi/` (generated)
- repo-root `cfg/` (generated Apache config; not site config)
- `backups/`
- Do not commit generated `auto.css`/`auto.js`; rebuild with `make static`.

### Source vs generated

- Source CSS/JS: `lib/static/**/auto/`, `flavours/.../static/.../auto/`, `archives/<id>/cfg/static/style/auto/`, `archives/<id>/cfg/static/javascript/auto/`.
- Generated: `archives/<id>/html/en/style/auto.css`, `archives/<id>/html/en/javascript/auto.js`.
- Source static pages: `archives/<id>/cfg/lang/en/static/*.xpage`, flavour `.xpage`.
- Generated static HTML: `archives/<id>/html/en/*.html`.
- Source templates: `cfg/templates/default.xml` inside archive, `lib/templates`, `flavours`.
- Source phrases: `cfg/lang/en/phrases/*.xml`.
- Site config: `archives/<id>/cfg/`; root `cfg/` is generated Apache, not site config.

## `cfg.d`, precedence, and load order

- `cfg.d` merges `lib/cfg.d` → `flavours/<flavour>/cfg.d` → `archives/<id>/cfg/cfg.d` by **filename**, sorted; later directory wins.
- Use `zz_*.pl` for archive overrides; exact same filename also overrides; numeric prefix alone can be shadowed.
- Current MVP uses `zz_mvp_fields.pl`, `zz_mvp_render.pl`, `zz_mvp_views.pl`, `zzz_local.css`.
- `cfg.d` runs sorted; don't rely on `40_views.pl` beating `views.pl`.
- `make reload` after `cfg.d`, phrase, template, workflow, citation edits; `make restart` if modules already loaded.
- `make dev-on` per-request config reload only; no Perl reload; not production.

### Single-callback gotcha

These are single coderefs, not lists; setting one replaces earlier version:

- `$c->{validate_eprint}`
- `$c->{validate_field}`
- `$c->{validate_document}`
- `$c->{can_request_view_document}`
- `$c->{can_user_view_document}`
- `$c->{eprint_status_change}`

Preserve existing logic: copy original + add behavior, or wrap previous `$c->{...}`; prefer `EP_TRIGGER_*` additive triggers. For security callbacks, preserve `ALLOW`/`DENY`/`USER` semantics; don't accidentally open restricted files. For `validate_eprint`, call previous validator and merge problems; empty list = valid.

### Triggers

- `EP_TRIGGER_VALIDATE_FIELD` for per-field checks; push DOM problem fragments.
- `$c->{validate_eprint}` for whole-record checks.
- `EP_TRIGGER_STATUS_CHANGE` / `$c->{eprint_status_change}` for publish hooks.
- `$c->add_dataset_trigger(...)` / `$c->add_trigger(...)` additive.
- Triggers run inside request; keep fast; queue slow/failing external work; log via `$repo->log`.
- `EP_TRIGGER_STATUS_CHANGE` into `archive` from not `archive` for publish.
- `EPrints::Const` documents `EP_TRIGGER_*`; read `.pm` POD before method signatures.

## Frontend constraints

- No frontend build step; no client-side app required; server-rendered XHTML.
- Per-page HTML generated by Perl Screen plugins; no per-page template for search/deposit/staff.
- Don't add markup by editing generated `html/`; override template/Screen plugin or `.xpage`.
- `cfg/templates/default.xml` XML must remain well-formed; unclosed tag → 500; `.xpage` same; preserve `epc:`/`epp:` structure.
- Use `<epc:phrase ref="..."/>` for dynamic names/labels; don't hardcode where phrase exists.
- Keep `archive_name` phrase dynamic; page title pattern `<title>page - archive_name</title>`.
- Navbar/footer currently hard-coded in `default.xml`; template edits affect every page; test one screen first; preserve XML.
- Phrase ids are case-sensitive strings; `:title`/`:desc` part of id; typo silently no change; custom fields may lack built-in English; don't delete custom-field overrides.
- `local.xml` currently has Indonesian staff/custom-field labels; keep IDs; rebuild static after phrase changes.
- `make reload` + `make restart` + `make static` + hard refresh for reliable text updates.
- `make static` regenerates `html/en`, `auto.css`, `auto.js`, copies images/theme; output generated.
- **mtime trap:** `make static` only rewrites auto bundle if source newer; `touch` or remove generated `auto.js`/`auto.css`; known `99_uploadmethod_file_max_size.js` not in bundle currently; harmless but verify.
- CSS order: project bundle before theme; plain class can lose; raise specificity (`#main ...`) or add last `<link>`; `zzz_local.css` sorts last in own bundle not necessarily after theme.
- Cache-bust auto bundles by mtime `auto_timestamp`; standalone images/favicon not auto cache-busted; favicon `?v=2`; hard refresh.
- `curl` bypasses browser cache; mod_perl needs `make restart`; static needs `make static`.
- `make apache` for host/port; `make static` for static; `make views` for browse; `make citations`; `make abstracts`.

## Metadata / subjects constraints

- Add fields in archive `zz_*.pl`; `name`, `type`, etc. match EPrints MetaField patterns; labels `eprint_fieldname_<field>`.
- After adding/removing DB-backed fields run `make update`, `make reload`, `make restart`, `make test`; update workflow/render/views/phrases.
- `divisions` is standard multi subject top `divisions`; `study_program` subject top `study_programs`; `advisor` repeatable compound `name` + `id`; `language` namedset `languages`.
- `thesis_type` actual values `diploma`, `masters`, `doctoral`, `postdoctoral`, `other`; Indonesian labels don't change values; don't assume readme simplified labels are actual values.
- `keywords` required; `abstract` required; `date` year required for thesis; `id_number` DOI/handle/local.
- `summary_page_metadata` replaces whole list; `browse_views` replaces whole array; `zz_` sorts last.
- `browse_link` must match view `id`; `make views`.
- `subjects` read DB; `cfg/subjects` source; `bin/import_subjects` replaces whole subject dataset; format `KEY:Title:PARENT_KEY:DEPOSITABLE`; `DEPOSITABLE=1` for assignable; `make subjects`, `make reload`, `make views`.
- Top-level `divisions`/`study_programs` must exist or error; current error `The top level subject ... does not exist`.
- `make update` for DB columns; `make reload` not enough for schema.

## Workflow constraints

- Current workflow stages: `type`, `files`, `core`.
- `files` includes `Upload` + `Documents`; `language` in documents is document-language, distinct from eprint `language`.
- `type=thesis` conditional `thesis_type` required; other type-specific requirements in XML; don't assume global required for all types.
- `divisions`, `study_program`, `language` required in current workflow; `advisor` optional.
- `creators` required except `book`/`book_section` case shown; `keywords`, `abstract`, `title` required; preserve existing conditions.
- Status: `inbox`, `buffer`, `archive`; normal user to buffer; editors/admins publish; don't bypass permission checks.
- `CSRF` protection configured; Screen actions must use `render_form`; don't hand-roll forms; `actions` + `allow_*` + `action_*`.
- `contact_email`, etc. may be collapsed; preserve XML comments/structure where possible.

## Security / access constraints

- Access per document; metadata/abstract public while file restricted.
- `security=public|validuser|staffonly`; `date_embargo` future non-public; `bin/lift_embargos`; `make embargo`.
- Server-side checks required; don't rely on hidden links.
- `can_request_view_document` `ALLOW`/`DENY`/`USER`; `can_user_view_document` `ALLOW`/`DENY`; preserve original policy.
- `staffonly` = staff only; `validuser` = any logged-in; `public` = anyone; owner/editor/admin cases in original callback must remain.
- `security` + `date_embargo` document fields; don't allow public embargoed file.
- CSRF; roles/privileges; `can_be_viewed`; `allow_*`; don't expose staff screens to normal users.
- Don't log secrets/API keys/passwords/session tokens; remove debug logging before commit.
- `make pass` uses `reset_admin_password.pl`, hashes with EPrints routine; no raw password in repo.
- No secrets in `docker-compose.yml`/`Dockerfile`/`Makefile`; use env substitution `{env:...}` style where relevant; `.env` ignored.
- `database.pl` in archive has dev DB credentials; not production secrets; don't commit production.
- `EP_ADMIN_*`, `EP_DB_*`, `DB_ROOT_PASSWORD` env; `EP_ARCHIVE_NAME`, `EP_ORGANISATION_NAME`, `EP_HOSTNAME`.
- `EPrints` generates URLs from `$c->{port}` 80; keep `80:80`; `EP_HOSTNAME`; `make apache`.

## Docker / operations constraints

- Normal workflow expects Docker Engine + Docker Compose; no host OS modifications; `make up`, `make down`, `make restart`, `make rebuild`, `make build`.
- `app` service builds `./Dockerfile`; `db` `mariadb:11.8`; app port `80:80`; `DB_HOST=db`; `depends_on` healthy; `restart=unless-stopped`; `ep_db`.
- `epadmin` refuses root; `su eprints`; `eprints` uid/gid 1000; host/container writable.
- `entrypoint.sh` runs as root initially then `su eprints`; `eprints` refuses root.
- `make` targets run `docker compose exec -T app su eprints -c "cd /opt/eprints3 && ..."`; `SERVICE=app`, `ARCHIVE=libuym_archive`, `DB_NAME=libuym_db`.
- `make restart` only app container; `make down` keeps DB; `make reset` destroys DB volume; `make rebuild` no-cache image.
- `make test` = `epadmin test <archive>`; `make wait` loops; `make logs`; `make ps`; `make shell`.
- `make backup` uses `mariadb-dump`, `MARIADB_ROOT_PASSWORD`, `mariadb`, named DB; tar `documents` + `cfg`.
- `make reset` asks `[y/N]`; only `y` proceeds.
- `make dev-off` before production.
- No `site_lib` mount by default.

## Perl / code style constraints

- Perl core EPrints style; `use strict`; preserve existing style; match surrounding code; not necessarily rewrite whole file.
- `my( $self, %args ) = @_;`, `my( $session, $dataset, $dataobj )` common; `$c` config; `$repo`/`$session`.
- Tab indentation in current custom `zz_*.pl`/core; preserve tabs in touched lines; don't reformat unrelated code.
- `1;` at end of `.pm`; package name matches path; `use base`/`our @ISA` per surrounding.
- `sub name { my(...) = @_; ... }`; `return`; `qw`, `[]`, `{}` per style.
- XML UTF-8; valid XML; phrase ids exact.
- `perl -c` inside container; `make test`; inspect Apache error log; EPrints logging uses Apache error log + `$repo->log`.
- Keep `strict`/`warnings`; no debug `warn` left; no secrets in code.
- `make restart` after `.pm` changes; already-loaded class not recompiled.

## Version control constraints

- `.gitignore` excludes `/archives/*/documents/`, `/archives/*/html/`, `/archives/*/var/`, `/archives/*/cgi/`, `/cfg/`, `.env`, `backups/`; `shared/reset_admin_password.pl` kept; other shared files treated uploads.
- Track `archives/<id>/cfg/` including real customizations; don't commit runtime data; no production secrets in tracked `database.pl`.
- `make backup` output `backups/` not committed.
- Don't commit generated docs diagrams output? Source docs tracked; generated `html/` not.
- Check `git diff`, `git diff --check`; no unrelated changes; user changes not reverted.
- `git pull`, `make up`, `make reload`, `make test` team loop.
- If core patch, document in commit + `docs/core-patches.md`; don't patch generated.
- Current `git status` includes pre-existing modifications/untracked; don't assume clean; don't revert.

## Known traps (from project docs/source)

- `cfg.d` numeric prefix shadowed by flavour same base name; use `zz_`.
- Single-callback replacement accidentally removes original validation/security.
- `subjects` DB vs `cfg/subjects`; reimport needed; missing `divisions` error.
- `make reload` doesn't reload Perl; `make restart`.
- `make update` needed for DB schema; `make reload` not enough.
- `make static` generated caches; mtime; hard refresh; `99_uploadmethod_file_max_size.js`.
- CSS order; theme after local; specificity.
- `.xpage` XML validity; `epc:` control tags; phrase ids; custom fields no built-in English.
- Static homepage old copy until `make static` + hard refresh.
- `make apache` for host/port; port `80:80`.
- `make reset` destroys DB; `make backup`.
- `make static` warning `Unrecognised file ... orcid.png` harmless per docs; don't ignore unknown warnings blindly.
- mod_perl not thread-safe; prefork.
- `epadmin` not root.
- `make restart` `make test` after core patch.
- `99_uploadmethod_file_max_size.js` sets `1024*1024*1024`; harmless currently but unbundled due mtime.

## What not to claim

- Don't claim `make test`, `make up`, `make backup`, restore, browser smoke tests, or Perl syntax checks passed unless actually run and observed.
- Don't claim unknown production configuration; defaults shown are repo defaults.
- Don't claim no uncommitted changes; check `git status`.
- Don't invent missing goals/roadmap; `spec.md` marks phases inferred.
- Don't name or rely on AI model identity in project docs; irrelevant to runtime.
