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
5. creates the initial admin user (`epadmin create_user`);
6. generates static pages and the Apache configuration;
7. enables the Apache include and starts the indexer.

On later boots the archive config is kept and only the schema is updated
(`epadmin update`), so your edits are never overwritten.

**Important:** `epadmin` refuses to run as root, so every EPrints command in the
entrypoint runs through `su eprints -c`.

## Files

| File | Purpose |
| --- | --- |
| `Dockerfile` | Ubuntu 24.04 + dependencies + source tree + mod_perl/prefork |
| `docker-compose.yml` | app + db services, bind mounts, environment |
| `entrypoint.sh` | unattended first-boot and every-boot setup |
| `.dockerignore` | keeps host data out of the build context |
| `shared/reset_admin_password.pl` | reset any user's password |
| `readme.md` | user-facing quick start and editing guide |

## Quick start

```bash
docker compose up -d --build
docker compose logs -f app
# http://localhost  →  admin / admin123
```

## Editing

See `readme.md` for the full file map and the commands to apply changes
(`epadmin reload`, `generate_static`, `generate_views`, `generate_apacheconf`).

## Resetting everything

```bash
docker compose down -v   # deletes the database volume
docker compose up -d --build
```

`./archives` is a host directory, so it survives `down -v`; delete it manually
if you want a completely fresh archive configuration.

## References

- EPrints 3.4.7 release notes: <https://wiki.eprints.org/w/EPrints_3.4.7>
- Ubuntu/Debian install guide: <https://wiki.eprints.org/w/Installing_EPrints_on_Debian/Ubuntu>
- Setting up an archive: <https://wiki.eprints.org/w/Setting_up_an_Archive>
