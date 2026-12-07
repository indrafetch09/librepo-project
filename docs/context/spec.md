# spec.md — librepo-project

> Context snapshot for this repository. Facts below were read from the source tree and docs; anything marked **Inferred** is a reconstruction, not a formal commitment already stored in the project. This file does not change requirements or authorize work outside the requested task.

## Identity

- **Project directory:** `librepo-project`
- **Software:** **EPrints 3.4.7** source tree, not a blank upstream checkout and not a separate frontend app.
- **Language/runtime:** Perl; server-rendered XHTML; Apache + `mod_perl`.
- **Database:** MariaDB 11.8 in Docker.
- **Deployment:** Docker Compose `app` + `db`; Ubuntu 24.04 app image; EPrints installed in container at `/opt/eprints3`; host source bind-mounted live.
- **Default archive:** `libuym_archive`
- **Default site name in source:** `Universitas Yatsi Madani Repository` (`archives/libuym_archive/cfg/lang/en/phrases/archive_name.xml`; `readme.md`); runtime env can also set `EP_ARCHIVE_NAME`.
- **Default DB/archive names:** `libuym_db`, `eprints`, `eprintsdb`, `libuym_archive`.
- **Default local admin:** `admin` / `admin123`; development only, not production.
- **Default local URL:** `http://localhost` on port `80`.

## Goals

1. Run EPrints 3.4.7 reproducibly from this source tree in Docker with no host OS modification.
2. Provide a simple team workflow: `make up`, `make test`, `make reload`, `make update`, `make restart`, `make static`, `make backup`.
3. Bootstrap a working repository automatically on first boot: DB + user, tables, subjects, admin, static pages, Apache config, indexer.
4. Keep the codebase live-editable while protecting core/flavour code: prefer archive configuration and archive plugins; patch `perl_lib/` only as a last resort.
5. Provide an institutional repository / thesis-skripsi MVP on top of EPrints `pub`, with Indonesian labels and Universitas Yatsi Madani branding.
6. Preserve normal EPrints behavior: metadata, deposit workflow, validation, search, browse, citations, OAI/static output, indexing, document storage, access control, embargo, backups.
7. Keep generated runtime data, secrets, uploads, caches, and Apache config out of version control while tracking archive customization.

## Features

### EPrints repository core

- `pub` flavour (`flavours/pub_lib/`) with EPrints core in `perl_lib/EPrints/`.
- Server-side screens under `EPrints::Plugin::Screen::*`, routed by `EPrints::ScreenProcessor` via `cgi/users/home?screen=...`.
- Datasets/data objects (`EPrint`, `Document`, `User`, `Subject`, etc.) backed by MariaDB.
- Validation hooks/triggers and publication-status triggers; document access checks; no client-side app requirement.
- Search, advanced search, browse views, citations, import/export, OAI 2.0, indexing, static pages, phrases, templates, plugins.
- Generated repository output under `archives/<id>/html/`, `var/`, `documents/`, `cgi/`; generated Apache config under repo-root `cfg/`.

### Deposit and publication workflow

- Three-stage eprint workflow in `archives/libuym_archive/cfg/workflows/eprint/default.xml`: `type` → `files` → `core`.
- Record statuses: `inbox` (draft), `buffer` (submitted/staff review), `archive` (published).
- Normal users can send to `buffer`; editors/admins can publish to `archive`.
- Core required fields include `type`, `title`, `abstract`, `creators` (except cases listed in workflow), `keywords`, `divisions`, `study_program`, `language`; type-specific requirements also apply.
- For `type=thesis`, `thesis_type` is required; `advisor` is optional.
- Files are separate documents with their own `security`, `license`, `date_embargo`, `embargo_reason`, etc.

### Thesis repository metadata (current MVP)

Archive-specific additions are in `archives/libuym_archive/cfg/cfg.d/zz_mvp_fields.pl` plus `pub` defaults; labels are in `cfg/lang/en/phrases/local.xml`.

| Field | Current meaning |
|---|---|
| `divisions` | Faculty/unit; standard EPrints subject field; tree `divisions`; labelled `Fakultas`. |
| `study_program` | Single programme/study program; subject tree `study_programs`; labelled `Program Studi`. |
| `advisor` | Repeatable compound `name` + optional `id`; labelled `Pembimbing`. |
| `language` | Language of the work; namedset `languages`; labelled `Bahasa`. |
| `thesis_type` | Type for theses; `set` in `pub`; actual values include `diploma`, `masters`, `doctoral`, `postdoctoral`, `other`; Indonesian labels map to Skripsi/Tesis/Disertasi/Post-Doktoral/Lainnya. |
| `keywords` | Core `longtext`, relabelled `Kata Kunci`; required in workflow. |
| `abstract` | Core `longtext`, relabelled `Abstrak`; required. |
| `date` | Date/year (`min_resolution=year`); labelled `Tahun`; required for theses. |
| `id_number` | Core `id`; DOI/handle/local number; rendered as possible DOI. |

- Public record metadata list: `keywords`, `study_program`, `advisor`, `language`, `id_number`, `subjects`, `divisions`, `datestamp`, `lastmod` (`zz_mvp_render.pl`).
- Browse views: `year`, `type`, `divisions`, `study_programs`, `subjects`, `creators` (`zz_mvp_views.pl`).
- Subjects are read from the **database**; `cfg/subjects` is the source for `make subjects`, not directly what public pages read.
- `bin/import_subjects` replaces the whole subject dataset; format `KEY:Title:PARENT_KEY:DEPOSITABLE`.
- Repository ships empty; no sample records.

### Access and embargo

- Access is per **document**, not per whole record; metadata/abstract can remain public while files are restricted.
- `security`: `public`, `validuser`, `staffonly`.
- `date_embargo` + non-public security can keep a file private until a date; `bin/lift_embargos` runs at boot/daily and `make embargo` runs it manually.
- Document security callbacks in `lib/cfg.d/security.pl` can be overridden in archive `zz_security.pl`; preserve original logic.
- Server-side checks protect restricted files; hiding a link is not enough.

### Docker / operations

- `docker-compose.yml`: `app` built from `./Dockerfile`, port `80:80`, `db` `mariadb:11.8`, named volume `ep_db`.
- Bind mounts: `./perl_lib`, `./flavours`, `./lib`, `./archives`, `./shared`; host changes are live.
- `entrypoint.sh`: waits for DB; creates DB/user/tables; bootstraps `pub` archive; imports subjects; creates admin; generates static/Apache; starts indexer; later boots preserve config and update schema.
- `epadmin` refuses root; run as `eprints` (`su eprints -c`); `eprints` uid/gid 1000.
- `Makefile` wraps `docker compose exec`; `ARCHIVE`, `SERVICE`, `COMPOSE`, `DB_NAME` can be overridden.
- `make backup` writes DB dump + `documents/` + `cfg/` tarball under `backups/`.
- `make reset` destroys DB volume after confirmation; `make rebuild` rebuilds image without cache.
- `.env` and `.gitignore` support per-developer secrets; generated data/uploads excluded; tracked archive `cfg/` retained.
- `make dev-on` reloads config per request; does not reload Perl modules; not for production.

### Frontend / presentation

- No JS build step and no client-side app; server-side XHTML.
- Shell: `cfg/templates/default.xml`; theme `lib/themes/apw_themes/`, `$c->{theme}` in `cfg.d/branding.pl`.
- Phrases in `cfg/lang/en/phrases/*.xml`, merged by id; custom labels in `local.xml`, `zz_id_ui.xml`, etc.
- Static pages from `cfg/lang/en/static/*.xpage`, generated to `html/en/`; `.xpage` is source, generated HTML is not.
- CSS/JS concatenated from `lib/static/**/auto/`, `flavours`, `cfg/static/**/auto/`; generated `auto.css`/`auto.js`; `make static`.
- Current site has Indonesian staff/custom-field overrides in `local.xml` while public homepage copy is English; navbar/footer are hard-coded in `default.xml`; untracked/modified static pages and CSS may exist in current working tree.

## Phases

**Inferred:** no formal roadmap file exists. Phases below reconstruct current state and safe next steps.

### Phase 0 — Docker/EPrints baseline

**Status:** implemented.

- EPrints 3.4.7 source + Docker; Ubuntu 24.04; Apache mod_perl prefork; MariaDB; automatic first boot; `make` wrappers; backup; admin reset; docs.

### Phase 1 — Thesis repository MVP + branding

**Status:** implemented/current; details in `readme.md` and `docs/`.

- Thesis metadata; deposit workflow; required fields; browse views; rendered fields; embargo; backups; subjects; pub flavour; `apw` theme; branding; navbar/footer; Indonesian labels; static content; core docs.

### Phase 2 — Verify and onboard real repository

**Status:** recommended next, not proven complete.

- Run `make test`, `make up`, `make wait`, inspect logs; smoke-test deposit `inbox`→`buffer`→`archive`.
- Replace example subjects with real campus list; `make subjects`, `make reload`, `make views`.
- Configure production `.env` secrets/hostname/site name; verify port 80; disable dev mode; review public/private data.
- Create `make backup`; test restore; then add real records.

### Phase 3 — Carefully deepen customization

**Status:** optional/future; requires task-specific approval.

- Add fields/workflow/validation/plugins in archive first; run `make update`, `make reload`, `make restart`, `make static`, `make test`.
- Add archive Screen plugins; use `plugin_alias_map`; preserve user callbacks.
- Only then consider a tracked core patch with rationale + test plan; never patch generated files.

## Non-goals / boundaries

- Not a replacement for EPrints core; not a separate SPA; no requirement for a JS build.
- No sample records by default.
- No production secrets or real campus data invented.
- No generated files under `html/`, `var/`, `documents/`, `cgi/`, repo-root `cfg/` edited by hand.
- No core/flavour patch when archive config/plugin can express the change.
- No new phase or feature should be inferred from this document; unknowns remain unknown.
