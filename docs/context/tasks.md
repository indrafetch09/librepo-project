# tasks.md — next steps

Small, actionable tasks. These are suggestions derived from current repo state; none are performed automatically by creating this file. Keep changes small, preserve unrelated work, and run checks after edits.

## 0. Workspace hygiene

- [ ] Re-run `git status --short` and identify pre-existing modifications/untracked files; do not overwrite user work.
- [ ] Keep these context files (`spec.md`, `architecture.md`, `tasks.md`, `constraints.md`) separate from product changes.
- [ ] Check `git diff --check` after edits.
- [ ] Create a feature branch for any code/config change: `git switch -c feature/<short-name>`.

## 1. Verify baseline stack

- [ ] Start stack: `make up`.
- [ ] Watch first boot: `make logs`; wait until ready: `make wait`.
- [ ] Run sanity check: `make test`.
- [ ] Open `http://localhost`; verify page renders; log in with configured admin (development default `admin` / `admin123` only).
- [ ] Confirm container services: `make ps`.
- [ ] Confirm nothing generated is accidentally staged (`git status --short`).

## 2. Smoke-test current repository MVP

- [ ] Log in as staff; **Manage deposits → New Item**.
- [ ] Create a `thesis` record in `inbox`; verify required fields: `title`, `abstract`, `creators`, `keywords`, `divisions`, `study_program`, `language`, `thesis_type`, `date`; verify `advisor` optional.
- [ ] Upload a document; set document `security`, `license`, `date_embargo`, `embargo_reason` where applicable.
- [ ] Move `inbox` → `buffer`; confirm normal user cannot publish; confirm editor/admin can move `buffer` → `archive`.
- [ ] Verify public record page shows `keywords`, `study_program`, `advisor`, `language`, `id_number`, `subjects`, `divisions`, `datestamp`, `lastmod`.
- [ ] Verify browse views `/view/year`, `/view/type`, `/view/divisions`, `/view/study_programs`, `/view/subjects`, `/view/creators`.
- [ ] Verify restricted file blocked logged-out; `staffonly` allowed for staff/editor/admin; `validuser` allowed logged-in; `public` allowed anyone.
- [ ] Test embargo: non-public + future `date_embargo`; run `make embargo` after date/use test data; verify becomes public. Use disposable test record.

## 3. Replace example subjects with real campus data

- [ ] Inspect `archives/libuym_archive/cfg/subjects`; current file format `KEY:Title:PARENT_KEY:DEPOSITABLE`.
- [ ] Replace example faculties/study programmes with real campus list; keep `divisions` top `ROOT:0` and `study_programs` top `ROOT:0`; `DEPOSITABLE=1` only for assignable leaves.
- [ ] Run `make subjects`, `make reload`, `make views`.
- [ ] Verify subject import replaced whole tree and no `divisions`/`study_programs` missing error.
- [ ] Re-check `/view/divisions` and `/view/study_programs`.

## 4. Confirm presentation/customization changes safely

- [ ] Review current uncommitted edits in `archives/libuym_archive/cfg/templates/default.xml`, `local.xml`, `archive_name.xml`, `index.xpage`, CSS, and new phrases/static pages; don't mix with unrelated changes.
- [ ] Run `make reload`, `make restart`, `make static` for phrase/template/static edits.
- [ ] Hard-refresh browser; verify `curl -s http://localhost/` title/h1.
- [ ] Check `zzz_local.css` specificity vs theme; inspect generated `html/en/style/auto.css` if CSS missing.
- [ ] Known trap: if `99_uploadmethod_file_max_size.js` or another new auto JS file isn't in bundle, `touch` source or remove `html/en/javascript/auto.js`, then `make static`; verify bundle.
- [ ] Keep Indonesian custom-field overrides; don't delete `study_program`, `advisor`, `language`, `thesis_type` phrases.
- [ ] If changing labels only, preserve phrase `id`s; rebuild static after phrase changes.

## 5. Add or change repository metadata safely

For a new field:

- [ ] Add minimal field in `archives/libuym_archive/cfg/cfg.d/zz_mvp_fields.pl` (or a new `zz_*.pl`; `zz_` sorts last).
- [ ] Add label phrase `eprint_fieldname_<field>` in `cfg/lang/en/phrases/local.xml` or `zz_*.xml`.
- [ ] Include field in `cfg/workflows/eprint/default.xml` if staff should edit; set `required` appropriately; consider type-specific `epc:if`.
- [ ] Add to `zz_mvp_render.pl` `summary_page_metadata` if shown publicly.
- [ ] Add/adjust `zz_mvp_views.pl` `browse_views`; ensure `browse_link` matches view `id`.
- [ ] If validation needed, use `EP_TRIGGER_VALIDATE_FIELD` or wrap `validate_eprint`; preserve previous callback.
- [ ] Run `make update`, `make reload`, `make restart`, `make views`, `make static`, `make test`.
- [ ] Test deposit, rendering, browse, export, logged-out access, DB column creation.
- [ ] Back up first (`make backup`) before risky data changes; test restore before relying on it.

## 6. Add an archive plugin safely

- [ ] Create plugin under `archives/libuym_archive/cfg/plugins/EPrints/Plugin/...`; class name matches file path.
- [ ] For Screen: subclass `EPrints::Plugin::Screen`; set `appears`, `actions`, `can_be_viewed`, `allow_*`, `render_form`; implement `action_*`; don't hand-roll unsafe form.
- [ ] Add phrases `Plugin/...:title`, etc.
- [ ] Run `perl -c` inside container; `make reload`; `make restart`.
- [ ] Test permissions, actions, CSRF, blank page, Apache error log; `make test`.
- [ ] To override existing plugin, prefer `plugin_alias_map`, new package name; hide replacement menu; preserve original logic.
- [ ] Keep triggers fast; queue slow/external work.

## 7. Production / secrets readiness

- [ ] Create `.env` (not committed); replace defaults: `DB_ROOT_PASSWORD`, `EP_DB_PASS`, `EP_ADMIN_PASSWORD`, `EP_ADMIN_EMAIL`.
- [ ] Set `EP_HOSTNAME`, `EP_ARCHIVE`, `EP_ARCHIVE_NAME`, `EP_ORGANISATION_NAME`, `EP_DB_NAME`, `EP_DB_USER`.
- [ ] Review `archives/libuym_archive/cfg/cfg.d/database.pl`; keep real production secrets out of tracked file; `database.pl` currently has dev defaults.
- [ ] Ensure `EP_ADMIN_PASSWORD=admin123` is not used in production; reset admin with `make pass PASSWORD=... EP_USER=admin`.
- [ ] Keep port `80:80`; don't map `8080:80`; run `make apache` after host/port changes.
- [ ] `make dev-off`; don't run `make dev-on` in production.
- [ ] Verify `.gitignore` excludes `.env`, `archives/*/documents/`, `archives/*/html/`, `archives/*/var/`, `archives/*/cgi/`, `/cfg/`, `backups/`.
- [ ] No generated files committed; no uploads committed; no secrets in commit messages/logs.

## 8. Backup / restore

- [ ] Run `make backup`.
- [ ] Confirm `backups/db-<timestamp>.sql` and `backups/files-<timestamp>.tar.gz` created.
- [ ] Restore test on separate/fresh instance: DB dump into `libuym_db` (or configured DB); `tar -xzf ... -C archives`; `make reload`; `make views`; `make test`.
- [ ] Verify records, uploaded documents, `cfg/`, embargo state after restore.
- [ ] Confirm `make reset` not used for routine cleanup; it destroys DB volume after confirmation.

## 9. Core patch discipline

Only if config/plugins cannot express the change:

- [ ] Smallest possible `perl_lib/EPrints/...` change.
- [ ] `make restart`; `make test`; exercise affected page/script; check Apache error log.
- [ ] `perl -c` target module.
- [ ] Record rationale in commit message; add short `docs/core-patches.md` entry.
- [ ] Plan reapplying/testing after EPrints upgrade; consider upstream.
- [ ] Never patch generated files under `archives/<id>/html/`, `var/`, `cgi/`, repo-root `cfg/`.

## 10. Docs / context maintenance

- [ ] Update `spec.md`, `architecture.md`, `constraints.md`, `readme.md`, `docs/*` when actual behavior changes.
- [ ] Keep facts distinct from inferred next steps; don't claim tests passed unless run.
- [ ] Keep `make test` as final config sanity check after changes.
