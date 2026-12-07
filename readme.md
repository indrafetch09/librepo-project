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
docker compose up -d --build
```

First start takes a couple of minutes: dependencies are installed at build
time, then the entrypoint creates the database, tables, `admin` user, static
pages and the Apache config.

Check the logs:

```bash
docker compose logs -f app
```

Open <http://localhost> and log in as `admin` / `admin123`.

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

Apply changes:

```bash
# after editing archive cfg.d / citations / workflows / phrases
docker compose exec app su eprints -c \
  "cd /opt/eprints3 && bin/epadmin reload <archive-id>"

# after editing static pages or templates
docker compose exec app su eprints -c \
  "cd /opt/eprints3 && bin/generate_static <archive-id>"

# after editing browse views
docker compose exec app su eprints -c \
  "cd /opt/eprints3 && bin/generate_views <archive-id>"

# after changing Apache-related config (host, port, aliases)
docker compose exec app su eprints -c \
  "cd /opt/eprints3 && bin/generate_apacheconf --replace <archive-id>"
docker compose exec app apache2ctl -k restart
```

After changing **metadata fields** (`eprint_fields.pl`), update the database:

```bash
docker compose exec app su eprints -c \
  "cd /opt/eprints3 && bin/epadmin update <archive-id>"
```

After changing **core Perl** (`perl_lib/`), just restart the container:

```bash
docker compose restart app
```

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

## Resetting the admin password

```bash
docker compose exec app su eprints -c \
  "perl /var/shared/reset_admin_password.pl <newpassword> [username]"
```

## Database access

```bash
docker compose exec db mariadb -uroot -proot libuym_db
```

## Starting / stopping

```bash
docker compose up -d      # start
docker compose down       # stop, keep data
docker compose down -v    # stop and delete the database + generated archive
```

> `down -v` deletes the database volume. The archive config lives in `./archives`
> on the host, but records and uploaded documents stored in the database are
> lost. Back up before using it.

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
docker compose logs -f app                 # container log
docker compose exec app bash               # shell
docker compose exec app su eprints -c \
  "cd /opt/eprints3 && bin/epadmin test <archive-id>"   # config sanity check
docker compose exec app su eprints -c \
  "cd /opt/eprints3 && bin/indexer status"
```
