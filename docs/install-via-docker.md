# Installing EPrints 3.4.7 via Docker

This directory is the **EPrints 3.4.7 source tree** plus a Docker setup that
runs it on any Linux host. The host OS is never touched; everything runs in
containers.

```
Your host (Docker Engine)
├── container: app  (built from ./Dockerfile)
│   └── Ubuntu 24.04
│       ├── Apache + mod_perl (prefork)   ← serves HTTP on port 80
│       ├── Perl + all EPrints modules
│       └── /opt/eprints3                 ← this source tree
│           ├── perl_lib   ← bind-mounted from ./perl_lib
│           ├── flavours   ← bind-mounted from ./flavours
│           ├── lib        ← bind-mounted from ./lib
│           └── archives   ← bind-mounted from ./archives
└── container: db
    └── MariaDB 11.8                      ← database (named volume ep_db)
```

## Why not the 3.4.4 approach verbatim?

The 3.4.4 image installed an `el7` RPM. EPrints 3.4.7 has **no RPM** — it is
distributed as source (`eprints-3.4.7.tar.gz` + `eprints-3.4.7-flavours.tar.gz`)
— so this setup installs the source tree directly at the path baked into
`perl_lib/EPrints/SystemSettings.pm` (`/opt/eprints3`).

Everything else follows the 3.4.4 image:

- AlmaLinux-style dependency completeness (here via the official Ubuntu guide)
- Apache prefork MPM instead of event (mod_perl / XML::LibXSLT segfault fix)
- archive bind-mounted from the host for live editing
- `/var/shared` folder for moving files in and out
- admin password reset helper
- fully automatic first-boot setup

## How first boot works

`entrypoint.sh` replaces the interactive `bin/epadmin create pub` session:

1. waits for MariaDB;
2. creates the database and a dedicated DB user;
3. bootstraps `archives/<id>/` from `flavours/pub_lib/defaultcfg` and writes
   `10_core.pl`, `database.pl`, `adminemail.pl`, `00_flavour.pl` and
   `archive_name.xml` (the files `epadmin create` would normally ask about);
4. creates the database tables (`epadmin create_tables`);
5. imports the subject tree from `cfg/subjects` (`bin/import_subjects`);
6. creates the initial admin user (`epadmin create_user`);
7. generates static pages and the Apache configuration;
8. enables the Apache include and starts the indexer.

On later boots the archive config is kept and only the schema is updated
(`epadmin update`), so your edits are never overwritten.

**Important:** `epadmin` refuses to run as root, so every EPrints command in the
entrypoint runs through `su eprints -c`.

## Files

| File                             | Purpose                                                      |
| -------------------------------- | ------------------------------------------------------------ |
| `Dockerfile`                     | Ubuntu 24.04 + dependencies + source tree + mod_perl/prefork |
| `docker-compose.yml`             | app + db services, bind mounts, environment                  |
| `entrypoint.sh`                  | unattended first-boot and every-boot setup                   |
| `Makefile`                       | team command wrapper (`make help` for the full list)         |
| `.dockerignore`                  | keeps host data out of the build context                     |
| `shared/reset_admin_password.pl` | reset any user's password                                    |
| `readme.md`                      | user-facing quick start and editing guide                    |

## Quick start

```bash
make up          # build if needed and start app + db
make logs        # follow the startup log
# http://localhost  →  admin / admin123
```

The repository starts **empty**; there is no sample data to clean up.

## Editing

See `readme.md` for the full file map. In short, after editing:

| Change                                             | Command         |
| -------------------------------------------------- | --------------- |
| `cfg.d`, phrases, templates, workflows, citations  | `make reload`   |
| Metadata fields (new DB columns)                   | `make update`   |
| `cfg/subjects` (faculties, programmes, categories) | `make subjects` |
| `.xpage` / homepage / static files                 | `make static`   |
| Browse views                                       | `make views`    |
| `perl_lib/` or `flavours/` Perl                    | `make restart`  |
| Host / port / aliases                              | `make apache`   |
| CSS/JS under `style/auto/`, `javascript/auto/`     | `make static`   |
| Expired embargoes                                  | `make embargo`  |
| Database + file backup                             | `make backup`   |

`make help` lists every target, including `make test`, `make db`, `make pass`
and `make dev-on`.

For the backend side — validation callbacks, status triggers, custom staff
screens, access rules and debugging — see
[`editing-backend.md`](editing-backend.md).

## MVP configuration

The archive config in `archives/<id>/cfg/` adds the thesis metadata
(`study_program`, `advisor`, `language`), the deposit workflow, the browse
views and Indonesian labels. The files are documented in `readme.md`.

One EPrints quirk worth knowing: `cfg.d` files from the archive and the
flavour are merged by **filename**, then sorted. An archive file with a
numeric prefix can therefore be overwritten by a flavour file with the same
base name (e.g. `views.pl`). Archive overrides use the `zz_` prefix so they
load last.

## Resetting everything

```bash
make reset       # deletes the database volume, then starts fresh
```

`./archives` is a host directory, so it survives a reset; delete it manually
if you want a completely fresh archive configuration.

## Version control

`.gitignore` keeps runtime data out of git (`archives/*/documents`, `html`,
`var`, `cgi`, generated `/cfg/`, `.env`) while allowing the archive
configuration in `archives/<id>/cfg/` to be committed. After a `git pull`,
run `make up` (if stopped), `make reload`, and `make test`.

## References

- EPrints 3.4.7 release notes: <https://wiki.eprints.org/w/EPrints_3.4.7>
- Ubuntu/Debian install guide: <https://wiki.eprints.org/w/Installing_EPrints_on_Debian/Ubuntu>
- Setting up an archive: <https://wiki.eprints.org/w/Setting_up_an_Archive>
