# EPrints 3.4.7 Docker Image

A Docker setup for **EPrints 3.4.7** built from this source tree, modelled on
the `eprints-3.4.4-docker` image:

- EPrints 3.4.7 (latest 3.4 release) installed from source into `/opt/eprints3`
- Ubuntu 24.04 LTS base, all dependencies resolved from the official guide
- Apache + mod_perl on the **prefork MPM** (same fix as the 3.4.4 image)
- MariaDB 11.8 in its own container
- The whole codebase is **bind-mounted from this repository**, so you edit it
  with your own editor and changes are live
- `/var/shared` (`./shared`) for easy file exchange with the container
- Admin password reset helper
- `Makefile` with one command per task (`make help`)
- Archive, database tables, admin user and static pages are created
  automatically on first boot

## Built-in User Details

**User**: `admin`

**Password**: `admin123`

## Architecture

```
host                                containers
├── ./perl_lib      ──bind──▶  /opt/eprints3/perl_lib     (core Perl code)
├── ./flavours      ──bind──▶  /opt/eprints3/flavours     (pub flavour)
├── ./lib           ──bind──▶  /opt/eprints3/lib          (templates, CSS, JS)
├── ./archives      ──bind──▶  /opt/eprints3/archives     (your repository)
├── ./shared        ──bind──▶  /var/shared                (file exchange)
└── ep_db volume               /var/lib/mysql             (database)
```

| Service | Image                   | Purpose                                |
| ------- | ----------------------- | -------------------------------------- |
| `app`   | built from `Dockerfile` | Apache + mod_perl + EPrints on port 80 |
| `db`    | `mariadb:11.8`          | database                               |

## Building and starting

```bash
make up          # build if needed and start app + db
make logs        # follow the startup log
```

First start takes a couple of minutes: dependencies are installed at build
time, then the entrypoint creates the database, tables, `admin` user, static
pages and the Apache config.

Open <http://localhost> and log in as `admin` / `admin123`.

The repository starts **empty** — there is no sample data. Add records through
the deposit workflow.

## Editing the codebase

Everything under `/opt/eprints3` is either the image copy or a bind mount from
this repository. The important places:

| Path (host)                                  | What it controls                                          |
| -------------------------------------------- | --------------------------------------------------------- |
| `perl_lib/EPrints/`                          | EPrints core Perl code (backend)                          |
| `flavours/pub_lib/`                          | The "pub" flavour: default metadata, workflows, citations |
| `lib/`                                       | Global templates, static CSS/JS, phrases                  |
| `archives/<archive-id>/cfg/`                 | Your repository's configuration (created on first boot)   |
| `archives/<archive-id>/cfg/cfg.d/*.pl`       | Metadata fields, search, e-mail, naming                   |
| `archives/<archive-id>/cfg/citations/`       | Record display styles                                     |
| `archives/<archive-id>/cfg/workflows/`       | Deposit/edit form definitions                             |
| `archives/<archive-id>/cfg/lang/en/phrases/` | UI text and labels                                        |
| `archives/<archive-id>/cfg/static/`          | Static pages, images, custom CSS/JS                       |
| `archives/<archive-id>/documents/`           | Uploaded files (don't hand-edit)                          |
| `archives/<archive-id>/html/`                | Generated pages (don't hand-edit)                         |

Apply changes with `make`:

| You changed                                                            | Command             |
| ---------------------------------------------------------------------- | ------------------- |
| `cfg/cfg.d/*.pl`, `phrases/`, `templates/`, `workflows/`, `citations/` | `make reload`       |
| Metadata fields (adds database columns)                                | `make update`       |
| `cfg/subjects` (faculties, study programmes, categories)               | `make subjects`     |
| `.xpage` pages, homepage, plain static files/images                    | `make static`       |
| Browse views                                                           | `make views`        |
| `perl_lib/` or `flavours/` Perl code                                   | `make restart`      |
| Host, port or aliases                                                  | `make apache`       |
| CSS/JS under `style/auto/` or `javascript/auto/`                       | `make static`       |

`make static` concatenates `cfg/static/style/auto/*.css` into
`html/en/style/auto.css`, which is served as `/style/auto-3.4.7.css`. The JS
bundle is built the same way. The bundle is **generated**, not assembled on
request, so refreshing the browser alone keeps showing the old file.

For backend changes — validation rules, publication hooks, custom staff
screens, access logic and debugging — see
[`docs/editing-backend.md`](docs/editing-backend.md). It explains when to use
configuration, when to add a plugin, and when (rarely) to patch `perl_lib/`.

Each `make` target is a thin wrapper around `docker compose exec`. The raw
command still works if you prefer it:

```bash
docker compose exec app su eprints -c \
  "cd /opt/eprints3 && bin/epadmin reload libuym_archive"
```

## Makefile commands

`make` with no arguments prints this list. Override the archive per command
with `make reload ARCHIVE=my_archive`.

| Command          | What it does                                                   |
| ---------------- | -------------------------------------------------------------- |
| `make up`        | Build if needed and start app + db                             |
| `make down`      | Stop containers, keep the database                             |
| `make restart`   | Restart the app container (after `perl_lib/` changes)          |
| `make build`     | Rebuild the image                                              |
| `make rebuild`   | Rebuild the image without cache                                |
| `make logs`      | Follow app logs                                                |
| `make ps`        | Container status                                               |
| `make shell`     | Bash shell in the app container                                |
| `make wait`      | Block until `epadmin test` passes                              |
| `make reload`    | Apply config/phrase/template/workflow changes                  |
| `make update`    | Update database columns after metadata changes                 |
| `make subjects`  | Import the subject tree from `cfg/subjects`                    |
| `make static`    | Regenerate static pages                                        |
| `make views`     | Regenerate browse views                                        |
| `make abstracts` | Mark abstract pages for regeneration                           |
| `make citations` | Refresh cached citations                                       |
| `make apache`    | Regenerate Apache config and restart Apache                    |
| `make embargo`   | Lift expired document embargoes                                |
| `make backup`    | Dump the database and archive files into `./backups/`          |
| `make test`      | `epadmin test` sanity check                                    |
| `make indexer`   | Indexer status                                                 |
| `make pass`      | Reset a password: `make pass PASSWORD=newpass [EP_USER=admin]` |
| `make db`        | MariaDB shell                                                  |
| `make reset`     | Delete the database volume and start fresh (asks first)        |
| `make dev-on`    | Developer mode: reload config on every request                 |
| `make dev-off`   | Turn developer mode off                                        |

`make dev-on` is the closest thing to a hot-reload loop: edit a config file,
refresh the browser, see the change. It still does **not** reload Perl modules
— use `make restart` for `perl_lib/`. Leave developer mode off in production.

## Version control (team)

Runtime data must never be committed, but the archive configuration **should**
be. The `.gitignore` in this repository already does that:

```text
/archives/*/documents/   # uploaded files
/archives/*/html/        # generated pages
/archives/*/var/         # xapian index, caches, timestamps
/archives/*/cgi/         # generated
/cfg/                    # generated Apache config
.env                     # per-developer secrets
```

So `git add -A` picks up `archives/<id>/cfg/` (your real customisations) and
skips the generated data. `shared/reset_admin_password.pl` is kept; other
files in `shared/` are treated as uploads.

A practical team loop:

```bash
git pull
make up            # start if not running
make reload        # apply any config changes that came in
make test          # confirm the repository config is valid
```

Conflicts will almost always be in `archives/<id>/cfg/` — small text files,
easy to review. `make test` is the post-merge sanity check.

> `archives/<id>/cfg/cfg.d/database.pl` holds local DB credentials. They are
> development defaults; do not put production secrets in a tracked file.

## Subjects (faculties and study programmes)

Subject fields such as `divisions` read from the **database**, not from
`cfg/subjects` directly. After editing the subject file, import it:

```bash
make subjects
make reload
make views
```

The file format is `KEY:Title:PARENT_KEY:DEPOSITABLE`:

```text
divisions:Fakultas:ROOT:0
fac_teknik:Fakultas Teknik:divisions:1
study_programs:Program Studi:ROOT:0
prodi_ti:Teknik Informatika:study_programs:1
```

`DEPOSITABLE` is `1` for subjects a record can be assigned to and `0` for the
top-level container nodes. The archive ships with example faculties and study
programmes; replace them with the campus list before importing real records.

`bin/import_subjects` **replaces** the whole subject dataset, so use the file
as the source of truth rather than mixing it with the web subject editor.
The entrypoint imports it automatically when the subject table is empty.

## Repository metadata (MVP)

The archive adds the fields needed for a thesis/skripsi repository on top of
the standard `pub` flavour:

| Field           | Label          | Type              | Notes                                   |
| --------------- | -------------- | ----------------- | --------------------------------------- |
| `divisions`     | Fakultas       | subject           | existing organisational field           |
| `study_program` | Program Studi  | subject           | tree `study_programs`                   |
| `advisor`       | Pembimbing     | compound, repeat  | name + optional ID                      |
| `language`      | Bahasa         | namedset          | ISO 639-1 (`id`, `en`, ...)             |
| `thesis_type`   | Jenis Tugas Akhir | set            | Skripsi / Tesis / Disertasi             |
| `keywords`      | Kata Kunci     | longtext          | core field, relabelled                  |
| `abstract`      | Abstrak        | longtext          | required in the workflow                |
| `date`          | Tahun          | date (year)       | required for theses                     |
| `id_number`     | Identifier     | id                | DOI / handle / local number             |

Files that control this:

| File                                             | Purpose                                  |
| ------------------------------------------------ | ---------------------------------------- |
| `cfg/cfg.d/zz_mvp_fields.pl`                     | field definitions                        |
| `cfg/cfg.d/zz_mvp_render.pl`                     | fields shown on the public record page   |
| `cfg/cfg.d/zz_mvp_views.pl`                      | browse views (type, faculty, programme)  |
| `cfg/workflows/eprint/default.xml`               | deposit/edit form and required fields    |
| `cfg/lang/en/phrases/local.xml`                  | Indonesian labels and access-level names |

> **Load order matters.** `cfg.d` files from the archive and the flavour are
> merged by **filename**, then sorted. A file named `40_views.pl` loads before
> the flavour's `views.pl` and is overwritten. Use `zz_*.pl` for archive
> overrides, or use exactly the same filename as the flavour file.

After changing metadata, run:

```bash
make update     # only when fields were added/removed
make reload
make views
```

### Deposit and publication workflow

Staff log in and use **Manage deposits → New Item**. A record moves through
three EPrints statuses:

| Status    | Meaning                                  |
| --------- | ---------------------------------------- |
| `inbox`   | draft / still being edited               |
| `buffer`  | submitted, waiting for staff review      |
| `archive` | published and visible in the catalogue   |

The action buttons on the item do the transitions (`Deposit`, `Move to
buffer`, `Move to archive`). Editors and admins can publish; a normal user can
only send a record to `buffer`.

## Access levels and embargo

Access is enforced per **document** (file), not per record: the metadata and
abstract stay public while the file is protected.

| Requirement                  | Document security            | Effect                                                        |
| ---------------------------- | ---------------------------- | ------------------------------------------------------------- |
| Open access                  | `public`                     | anyone can download                                           |
| Metadata-only / restricted   | `staffonly`                  | record and abstract public; file only for editor/admin/owner  |
| Restricted / internal        | `staffonly` or `validuser`   | `validuser` = any logged-in user; `staffonly` = staff only    |
| Embargo                      | `public` + `date_embargo`    | file stays private until the date, then becomes public        |

The access labels are overridden in `cfg/lang/en/phrases/local.xml`.
`bin/lift_embargos` runs when the container starts and once a day in the
background; `make embargo` runs it immediately.

The document handler checks `security` server-side, so a restricted file is
not reachable even if someone copies its URL.

## Backup and restore

```bash
make backup
```

Writes two files into `backups/` (ignored by git):

- `db-<timestamp>.sql` — full MariaDB dump
- `files-<timestamp>.tar.gz` — `archives/<id>/documents/` and `cfg/`

Restore on the same or a fresh installation:

```bash
docker compose exec -T db sh -c \
  'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" libuym_db' < backups/db-<timestamp>.sql
tar -xzf backups/files-<timestamp>.tar.gz -C archives
make reload
make views
```

Test a restore before relying on it. The database volume (`ep_db`) is separate
from `./archives`; losing one without the other loses records or files.

## Configuration

Defaults live in `docker-compose.yml` and can be overridden with a `.env` file:

| Variable            | Default           | Meaning                                  |
| ------------------- | ----------------- | ---------------------------------------- |
| `EP_ARCHIVE`        | `libuym_archive`  | Archive ID (directory under `archives/`) |
| `EP_HOSTNAME`       | `localhost`       | Repository hostname                      |
| `EP_DB_NAME`        | `libuym_db`       | Database name                            |
| `EP_DB_USER`        | `eprints`         | Database user                            |
| `EP_DB_PASS`        | `eprintsdb`       | Database password                        |
| `EP_ADMIN_USER`     | `admin`           | Initial admin username                   |
| `EP_ADMIN_PASSWORD` | `admin123`        | Initial admin password                   |
| `EP_ADMIN_EMAIL`    | `admin@localhost` | Admin e-mail                             |
| `DB_ROOT_PASSWORD`  | `root`            | MariaDB root password                    |

## Resetting a password

```bash
make pass PASSWORD=newpassword            # user admin
make pass PASSWORD=newpassword EP_USER=editor
```

The script hashes the password with EPrints' own routine and verifies it, so
the new password works immediately. The raw command is:

```bash
docker compose exec app su eprints -c \
  "perl /var/shared/reset_admin_password.pl <newpassword> [username]"
```

## Database access

```bash
make db
```

Opens a MariaDB shell for `libuym_db` inside the db container. The raw
equivalent is `docker compose exec db mariadb -uroot -proot libuym_db`.

## Starting / stopping

```bash
make up       # start (builds on first run)
make down     # stop, keep data
make reset    # stop, delete the database volume, start fresh (asks first)
```

`make reset` deletes the database volume. The archive config lives in
`./archives` on the host, but records and uploaded documents stored in the
database are lost. Back up before using it.

## Notes

- **Why no RPM?** EPrints 3.4.7 is distributed as source (`eprints-3.4.7.tar.gz`
  and `eprints-3.4.7-flavours.tar.gz`); unlike 3.4.4 there is no `el7` RPM.
  This image installs the source tree directly.
- **uid 1000**: the `eprints` user is forced to uid/gid 1000 so the bind-mounted
  files created on the host (and in the container) stay writable from both sides.
- **Port 80**: EPrints generates its URLs from `$c->{port}` (80) and Apache
  listens on 80 inside the container. Mapping `80:80` keeps login redirects and
  cookies working; mapping e.g. `8080:80` breaks the login redirect flow.
- **prefork MPM**: mod_perl is not thread-safe; the 3.4.4 image also used
  prefork to avoid `XML::LibXSLT` segfaults.

## Troubleshooting

```bash
make logs                                  # container log
make shell                                 # bash in the app container
make test                                  # epadmin test (config sanity check)
make indexer                               # indexer status
docker compose ps                          # container status
```

If a page looks stale after a config change, `make reload` and hard-refresh the
browser (CSS/JS in `auto/` is rebuilt on request, but the browser may cache it).
If Perl code changed, `make restart` — mod_perl keeps compiled modules in memory.

**"The top level subject (id=divisions) ... does not exist"** means the subject
tree is not in the database. Run `make subjects`, then `make reload` and
`make views`. See the Subjects section above.
