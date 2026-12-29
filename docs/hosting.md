# Hosting & Public URL Guide

This guide evaluates the practical ways to host **librepo-project** (EPrints 3.4.7 for Universitas Yatsi Madani) and expose it over a public HTTPS URL, along with the EPrints-specific requirements you must handle before going live.

---

## 1. Platform Requirements (Linux vs. Windows Server)

This repository runs EPrints 3.4.7 inside Ubuntu 24.04 containers (see [`Dockerfile`](../Dockerfile) and [`docker-compose.yml`](../docker-compose.yml)).

### Can it run on Windows Server?

- **Native Windows Server (IIS or Win32 Apache + Strawberry Perl): Not viable.**
  - EPrints 3.4.7 requires **Apache 2 + `mod_perl2` with `mpm_prefork`** because `mod_perl2` + `XML::LibXSLT` is not thread-safe and segfaults under threaded MPMs (Windows Apache only uses the threaded `mpm_winnt` MPM).
  - [`entrypoint.sh`](../entrypoint.sh) and `bin/epadmin` rely on POSIX user/group switching (`su eprints -c`, UID 1000, `chmod g+ws`), PID files (`var/indexer.pid`), and the `/opt/eprints3` UNIX path baked into `perl_lib/EPrints/SystemSettings.pm`.
  - Document indexing and thumbnailing depend on Linux CLI packages (`poppler-utils`, `ghostscript`, `antiword`, `imagemagick`, `texlive`, `libsearch-xapian-perl`).
- **Windows Server via VM / Docker:**
  - **Do not rent Windows Server on AWS EC2** just to run Linux containers—it adds ~40–50% Windows licensing overhead, Docker Desktop is not licensed/intended for Windows Server production, and standard EC2 instances do not support nested Hyper-V virtualization.
  - Only use Windows Server if the campus **already owns an on-premise Windows Server machine**. In that case, create an **Ubuntu 24.04 LTS VM inside Hyper-V** and run Docker Engine inside Ubuntu.

### Platforms That Will Not Work

- **Static / Serverless platforms (Vercel, Netlify, Cloudflare Pages, GitHub Pages):** Cannot run Apache + `mod_perl2`, MariaDB, background `bin/indexer`, or persistent local PDF uploads.
- **Standard PHP Shared Hosting / cPanel:** Does not provide `mod_perl2` with `mpm_prefork`, root `apt` system dependencies, or persistent background indexer daemons.

---

## 2. Hosting Options Compared

| Option                                                         | Time to URL   | Estimated Cost              | Custom Domain (`repository.uym.ac.id`)?             | Best For                                                                                                 |
| -------------------------------------------------------------- | ------------- | --------------------------- | ------------------------------------------------ | -------------------------------------------------------------------------------------------------------- |
| **Cloudflare Tunnel (`cloudflared`)** on local/campus PC or VM | ~10 min       | **$0** (existing PC/server) | Yes (named tunnel) or free `*.trycloudflare.com` | Zero-VPS public HTTPS URL behind campus NAT/firewall without port forwarding                             |
| **Tailscale Funnel** on local/campus PC                        | ~5 min        | **$0** (free tier)          | `*.ts.net` URL only                              | Fastest demo / UAT review for lecturers and internal testing                                             |
| **Docker PaaS (Fly.io / Railway / Render)**                    | ~15–20 min    | ~$10–$25/mo                 | Yes + auto `*.fly.dev` / `*.up.railway.app`      | Managed cloud URL without Linux server administration                                                    |
| **AWS Lightsail or ID/SG VPS + Apache SSL** _(Recommended)_    | ~20–30 min    | ~$10–$24/mo                 | Yes (server SSL / Certbot)                       | Best production balance for an Indonesian university (flat pricing, low latency, generous PDF bandwidth) |
| **AWS EC2 (Ubuntu 24.04) + Apache SSL**                        | ~30–45 min    | ~$30–$45/mo (+ egress)      | Yes (server SSL / Certbot or ALB + ACM)          | Campuses already standardized on AWS VPC, IAM, S3, and optional RDS MariaDB                              |
| **Campus On-Premise Linux Server / VM (Docker or Native)**     | Depends on IT | **$0** (existing hardware)  | Yes (`repository.uym.ac.id`)                        | Full campus data residency using existing university infrastructure and existing SSL certificates        |

### Option Notes

1. **AWS Lightsail / Indonesia–Singapore VPS + Apache SSL _(Recommended for Production)_**
   - **AWS Lightsail** (`Ubuntu 24.04`): $12/mo (2 GB RAM / 60 GB SSD / 3 TB transfer) or **$24/mo (4 GB RAM / 80 GB SSD / 4 TB transfer)** with a static IP and flat outbound bandwidth pricing (important when students download PDF theses).
   - **Local ID / Singapore VPS** (Biznet Gio, IDCloudHost, NevaCloud, DigitalOcean SGP, Vultr SGP): Low latency from Indonesia and predictable monthly pricing.
   - Apache inside the container terminates HTTPS directly on port `443` using your server's SSL certificates (existing campus cert or Certbot/Let's Encrypt mounted read-only into `/etc/apache2/ssl`). No separate reverse-proxy container is required.

2. **AWS EC2 (Ubuntu 24.04 LTS)**
   - Recommended instance: **`t3.medium`** (2 vCPU, 4 GB RAM) + **50–100+ GB `gp3` EBS volume** + Elastic IP + Security Group opening only ports `22`, `80`, and `443`.
   - Note that standard EC2 bills outbound internet transfer (~$0.09/GB after free tier); for high PDF download volume, Lightsail or putting Cloudflare in front helps control egress cost.
   - Database can stay in the MariaDB 11.8 Docker container (with daily `make backup` synced to Amazon S3) or move to **Amazon RDS for MariaDB**.

3. **Cloudflare Tunnel (`cloudflared`)**
   - Run the existing Docker Compose stack on an always-on campus Linux PC/VM and attach a `cloudflared` container pointing to the app container.
   - No static public IP or router port forwarding is required.
   - Trade-offs: Uptime depends on host power/internet; Cloudflare's free tier limits a single HTTP upload to **100 MB** (sufficient for standard PDF theses).

4. **Tailscale Funnel**
   - Exposes the running container via a free HTTPS URL (`https://<node>.<tailnet>.ts.net`) in minutes, or keeps it private to invited Tailscale users for internal review.

5. **Docker PaaS (Fly.io / Railway / Render)**
   - Builds directly from [`Dockerfile`](../Dockerfile) and provides instant HTTPS.
   - **Mandatory requirement:** Mount a **persistent disk volume** to `/opt/eprints3/archives` (otherwise uploaded PDFs are lost on every redeploy) and provision at least **2–4 GB RAM** plus a persistent MariaDB instance.

---

## 3. Recommended Server Sizing

| Resource    | Minimum (Low Traffic / Staging) | Recommended (Campus Production) | Why                                                                                                       |
| ----------- | ------------------------------- | ------------------------------- | --------------------------------------------------------------------------------------------------------- |
| **CPU**     | 2 vCPU                          | 2+ vCPU                         | PDF indexing (`pdftotext`), Xapian, ImageMagick thumbnails                                                |
| **RAM**     | 2 GB (+ 2 GB swap)              | **4 GB** (+ 2 GB swap)          | Apache `mpm_prefork` + `mod_perl2` loads Perl/EPrints per worker (~80–150 MB each) alongside MariaDB 11.8 |
| **Storage** | 40 GB SSD                       | **80–100+ GB SSD/EBS**          | `archives/libuym_archive/documents/` grows steadily as PDFs are deposited                                 |
| **OS**      | Ubuntu 24.04 LTS                | Ubuntu 24.04 LTS                | Matches Docker Engine + existing repo workflow                                                            |

---

## 4. Target Production Architecture

```mermaid
flowchart LR
    U["Users / Google Scholar / OAI-PMH"] -->|"HTTPS 443\n(HTTP 80 -> 301 HTTPS)"| APP["EPrints 3.4.7 Container\n(Apache prefork + mod_perl2 + mod_ssl\nEPrints_Secure = yes)"]
    CERT["Host SSL Certs\n(./ssl or /etc/letsencrypt, ro)"] -.->|"Mounted"| APP
    APP -->|SQL 3306| DB["MariaDB 11.8\n(Docker Volume or RDS)"]
    APP -->|PDFs & Config| DISK["Persistent Storage\n(./archives/libuym_archive/)"]
    CRON["Daily Cron\n(make backup)"] -->|Off-site Copy| S3["Amazon S3 / Backup Storage"]
```

---

## 5. Production Docker Compose Setup (`https://repository.uym.ac.id/`)

This repository includes a **separate production Docker Compose stack** so local development (`http://localhost`) and production (`https://repository.uym.ac.id/`) never interfere with each other.

### Dev vs. Production Files

| File                                                                                                      | Role                                                                                                                                                                                                                                                                                 |
| --------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| [`docker-compose.yml`](../docker-compose.yml)                                                             | Local development (`http://localhost` on port `80`, live bind mounts for `perl_lib`, `flavours`, `lib`, `archives`). No `.env` file needed.                                                                                                                                           |
| [`docker-compose.prod.yml`](../docker-compose.prod.yml)                                                   | Standalone production stack (`db`, `app`). Apache inside `app` terminates HTTPS directly on `443` (with `80` redirecting to HTTPS) and mounts `./archives`, `./shared`, and your host SSL directory (`${SSL_HOST_DIR:-./ssl}:/etc/apache2/ssl:ro`).                                |
| [`.env.prod.example`](../.env.prod.example)                                                               | Production environment template including SSL certificate paths (copy to `.env` on the server; never commit `.env` or `.env.prod`).                                                                                                                                                   |
| [`archives/libuym_archive/cfg/cfg.d/11_env_core.pl`](../archives/libuym_archive/cfg/cfg.d/11_env_core.pl) | Active only when `EP_SECURE_HOST` is set; switches EPrints to site-wide HTTPS (`host => undef`, `securehost`, `secureport => 443`) before `20_baseurls.pl`, `misc.pl`, and `oai.pl` compute URLs.                                                                                     |
| [`archives/libuym_archive/cfg/cfg.d/zz_env_prod.pl`](../archives/libuym_archive/cfg/cfg.d/zz_env_prod.pl) | Active only when `EP_SECURE_HOST` is set; overrides DB credentials, `adminemail`, `csrf_token_salt`, and `oai->{v2}->{archive_id}` from runtime config.                                                                                                                               |
| [`entrypoint.sh`](../entrypoint.sh)                                                                       | When `EP_SECURE_HOST` is set, writes `/opt/eprints3/cfg/prod_env.pl` (owned by `eprints:eprints`, mode `640`), syncs the MariaDB user password, regenerates Apache configs, and configures either `EP_SSL_MODE=proxy` (HTTP `:80` with `apache_ssl.conf` for Cloudflare Flexible / upstream TLS proxy) or `EP_SSL_MODE=apache` (direct `mod_ssl` on `:443`). |

> **Important (`.env` on local vs. production):**
>
> - **Local machine:** Do **not** create a `.env` with production passwords—just run `make up` (`http://localhost` stays intact).
> - **Production server:** Copy `.env.prod.example` to `.env`, replace all `REPLACE_WITH_*` values, and run `make ENV=prod ...`.
> - If you ever switch between `make ENV=prod up` and `make up` on the same host checkout, re-run `make static && make views && make abstracts` so cached static pages, browse views, and abstract HTML rebuild with the right `base_url`.

### Deploying on a Linux Server (EC2 / Lightsail / VPS)

1. Point DNS `A` record for `repository.uym.ac.id` to the server's public IP and allow firewall ports `22`, `80`, and `443`.
2. Clone the repository, place your SSL certificate & key, and create `.env`:

```bash
mkdir -p ssl
cp /path/to/fullchain.pem ssl/fullchain.pem
cp /path/to/privkey.pem ssl/privkey.pem
chmod 600 ssl/privkey.pem

cp .env.prod.example .env
openssl rand -hex 32   # use output for EP_CSRF_SALT
nano .env              # set DB_ROOT_PASSWORD, EP_DB_PASS, EP_ADMIN_PASSWORD, EP_CSRF_SALT
```

   > **Using existing host Certbot certificates (`/etc/letsencrypt`)?** Set `SSL_HOST_DIR=/etc/letsencrypt`, `SSL_CERT_FILE=/etc/apache2/ssl/live/repository.uym.ac.id/fullchain.pem`, and `SSL_KEY_FILE=/etc/apache2/ssl/live/repository.uym.ac.id/privkey.pem` in `.env` (mount the entire `/etc/letsencrypt` directory so `live/` symlinks resolve inside the container).

3. Build, start, and initialize the production stack:

```bash
make ENV=prod up
make ENV=prod wait
make ENV=prod subjects
make ENV=prod static
make ENV=prod views
make ENV=prod test
```

4. To reset or rotate the admin password later:

```bash
make ENV=prod pass PASSWORD='<strong-password>' EP_USER=admin
```

---

## 6. How Production HTTPS, Secrets, SMTP & Backups Work

### A. Secrets & Tracked Dev Defaults

The tracked archive files ([`database.pl`](../archives/libuym_archive/cfg/cfg.d/database.pl), [`csrf_protection.pl`](../archives/libuym_archive/cfg/cfg.d/csrf_protection.pl), [`adminemail.pl`](../archives/libuym_archive/cfg/cfg.d/adminemail.pl), [`10_core.pl`](../archives/libuym_archive/cfg/cfg.d/10_core.pl)) remain safe local defaults. In production (`docker-compose.prod.yml`), [`entrypoint.sh`](../entrypoint.sh) snapshots the required environment variables into `/opt/eprints3/cfg/prod_env.pl` (inside the container, ignored by Git), and [`11_env_core.pl`](../archives/libuym_archive/cfg/cfg.d/11_env_core.pl) + [`zz_env_prod.pl`](../archives/libuym_archive/cfg/cfg.d/zz_env_prod.pl) override the dev defaults at load time.

### B. Production HTTPS Modes (`EP_SSL_MODE=proxy` vs `EP_SSL_MODE=apache`)

EPrints generates absolute URLs (`base_url`, `perl_url`, OAI-PMH, login redirects) from `10_core.pl` / `11_env_core.pl` and [`lib/cfg.d/20_baseurls.pl`](../lib/cfg.d/20_baseurls.pl).

Setting `EP_SECURE_HOST=repository.uym.ac.id` enables site-wide HTTPS (`$c->{host} = undef; $c->{securehost} = 'repository.uym.ac.id'; $c->{secureport} = 443;`). Choose how TLS terminates via `EP_SSL_MODE` in `.env`:

- **`EP_SSL_MODE=proxy` (default — Cloudflare Flexible or upstream campus reverse proxy):**
  - Cloudflare / the upstream proxy terminates HTTPS on `443` and forwards HTTP to port `80` on this server.
  - `entrypoint.sh` replaces the port-`80` `RedirectPermanent` vhost with `Include /opt/eprints3/cfg/apache_ssl.conf` (`PerlSetVar EPrints_Secure yes`, `SetEnv HTTPS on`), preventing `301` redirect loops while EPrints still serves `https://repository.uym.ac.id/...` URLs. No SSL cert files are needed inside the container.
- **`EP_SSL_MODE=apache` (direct Apache `mod_ssl` on `:443` — Cloudflare Full / Full Strict or direct DNS):**
  - Port `80` redirects permanently to `https://repository.uym.ac.id/`.
  - `entrypoint.sh` enables `mod_ssl` + `mod_headers` and writes `zz-eprints-ssl.conf` (`<VirtualHost *:443>`) using your mounted `SSL_CERT_FILE` / `SSL_KEY_FILE` plus `Include /opt/eprints3/cfg/apache_ssl.conf`.

- **Why `EPrints_Secure yes` matters in both modes:** In [`perl_lib/EPrints/Apache/Rewrite.pm`](../perl_lib/EPrints/Apache/Rewrite.pm), if `securehost` is set and `EPrints_Secure` is not `"yes"`, EPrints redirects `/cgi/users/home`, `/cgi/register`, and `/cgi/reset_password` to `https://...` repeatedly—causing an **infinite redirect loop**.
- After changing hostname, port, or SSL mode, run `make ENV=prod up` (and `make ENV=prod static && make ENV=prod views && make ENV=prod abstracts` if host/port changed).

> **Deploying natively on a Linux server without Docker?** Install the packages from [`Dockerfile`](../Dockerfile), place the repo at `/opt/eprints3`, set `$c->{host} = undef; $c->{securehost} = 'repository.uym.ac.id';`, run `bin/generate_apacheconf --replace libuym_archive`, include `/opt/eprints3/cfg/apache.conf` globally, and include `/opt/eprints3/cfg/apache_ssl.conf` inside your server's existing `<VirtualHost *:443>`.

### C. Outbound Email (SMTP)

[`lib/cfg.d/email.pl`](../lib/cfg.d/email.pl) defaults to `EPrints::Email::send_mail_via_smtp`. For user registration, password reset, and review notifications to work in production, configure a real SMTP relay (campus mail server, Google Workspace SMTP relay, or Amazon SES) and set a valid `EP_ADMIN_EMAIL` (e.g. `perpustakaan@uym.ac.id`).

### D. Persistence & Automated Off-Site Backups

Two things hold all irreplaceable campus data:

1. **MariaDB database** (`ep_db` Docker volume or Amazon RDS)
2. **Uploaded documents & config** (`archives/libuym_archive/documents/` and `archives/libuym_archive/cfg/`)

Schedule daily backups on the host using [`Makefile`](../Makefile):

```bash
make ENV=prod backup
```

This creates `backups/db-<timestamp>.sql` and `backups/files-<timestamp>.tar.gz`. Sync `./backups/` off-site daily (for example, to an encrypted Amazon S3 bucket or Backblaze B2) and periodically test restoring onto a fresh container.

---

## 7. Go-Live Verification Checklist

After deploying to your chosen host:

- [ ] `make ENV=prod test` passes inside the container with zero errors.
- [ ] `make ENV=prod subjects`, `make ENV=prod reload`, `make ENV=prod static`, and `make ENV=prod views` have been run.
- [ ] `https://repository.uym.ac.id/` loads with a valid TLS certificate and no mixed-content warnings.
- [ ] Static images, favicon, and theme icons return `200 OK`: `/images/logo-uym-bg.png`, `/images/favicon.png`, `/style/images/uym-gedung.png`, and `/apw_template/styles/font-awesome.min.css`.
- [ ] `https://repository.uym.ac.id/cgi/users/home` logs in cleanly with no HTTPS redirect loop.
- [ ] Default `admin123` password, `CHANGEME` CSRF salt, and dev DB password are all replaced in `.env`.
- [ ] Test thesis deposit: upload PDF, approve to live archive, verify download and browse views (`/view/divisions`, `/view/study_programs`, `/view/subjects`).
- [ ] `https://repository.uym.ac.id/cgi/oai2?verb=Identify` reports `https://repository.uym.ac.id/cgi/oai2` and `repository.uym.ac.id`.
- [ ] `make ENV=prod backup` runs cleanly and copies off-site.
- [ ] Firewall allows only SSH (`22`, ideally key-only/IP-restricted), HTTP (`80`), and HTTPS (`443`).
