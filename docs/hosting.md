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

| Option                                                         | Time to URL   | Estimated Cost              | Custom Domain (`repository.uym.ac.id`)?          | Best For                                                                                                 |
| -------------------------------------------------------------- | ------------- | --------------------------- | ------------------------------------------------ | -------------------------------------------------------------------------------------------------------- |
| **Cloudflare Tunnel (`cloudflared`)** on local/campus PC or VM | ~10 min       | **$0** (existing PC/server) | Yes (named tunnel) or free `*.trycloudflare.com` | Zero-VPS public HTTPS URL behind campus NAT/firewall without port forwarding                             |
| **Tailscale Funnel** on local/campus PC                        | ~5 min        | **$0** (free tier)          | `*.ts.net` URL only                              | Fastest demo / UAT review for lecturers and internal testing                                             |
| **Docker PaaS (Fly.io / Railway / Render)**                    | ~15–20 min    | ~$10–$25/mo                 | Yes + auto `*.fly.dev` / `*.up.railway.app`      | Managed cloud URL without Linux server administration                                                    |
| **AWS Lightsail or ID/SG VPS + Caddy** _(Recommended)_         | ~20–30 min    | ~$10–$24/mo                 | Yes (automatic Let's Encrypt)                    | Best production balance for an Indonesian university (flat pricing, low latency, generous PDF bandwidth) |
| **AWS EC2 (Ubuntu 24.04) + Caddy**                             | ~30–45 min    | ~$30–$45/mo (+ egress)      | Yes (Caddy Let's Encrypt or ALB + ACM)           | Campuses already standardized on AWS VPC, IAM, S3, and optional RDS MariaDB                              |
| **Campus On-Premise VM + IT Reverse Proxy**                    | Depends on IT | **$0** (existing hardware)  | Yes (`repository.uym.ac.id`)                     | Full campus data residency using existing university infrastructure                                      |

### Option Notes

1. **AWS Lightsail / Indonesia–Singapore VPS + Caddy _(Recommended for Production)_**
   - **AWS Lightsail** (`Ubuntu 24.04`): $12/mo (2 GB RAM / 60 GB SSD / 3 TB transfer) or **$24/mo (4 GB RAM / 80 GB SSD / 4 TB transfer)** with a static IP and flat outbound bandwidth pricing (important when students download PDF theses).
   - **Local ID / Singapore VPS** (Biznet Gio, IDCloudHost, NevaCloud, DigitalOcean SGP, Vultr SGP): Low latency from Indonesia and predictable monthly pricing.
   - Pair Docker Compose with **Caddy** (`caddy:2-alpine`) to get automatic HTTPS certificate provisioning and renewal.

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
    U["Users / Google Scholar / OAI-PMH"] -->|HTTPS 443| EDGE["TLS Edge\n(Caddy / Cloudflare Tunnel /\nFly.io / Railway / AWS ALB)"]
    EDGE -->|HTTP 8080\nInternal Network| APP["EPrints 3.4.7 Container\n(Apache prefork + mod_perl2\nEPrints_Secure = yes)"]
    APP -->|SQL 3306| DB["MariaDB 11.8\n(Docker Volume or RDS)"]
    APP -->|PDFs & Config| DISK["Persistent Storage\n(./archives/libuym_archive/)"]
    CRON["Daily Cron\n(make backup)"] -->|Off-site Copy| S3["Amazon S3 / Backup Storage"]
```

---

## 5. Required Production Changes Before Going Public

Before exposing this repository on a public URL, address these four items:

### A. Replace Development Defaults & Tracked Secrets

Currently, the repository contains local development defaults:

- [`archives/libuym_archive/cfg/cfg.d/database.pl`](../archives/libuym_archive/cfg/cfg.d/database.pl) (`dbpass => 'eprintsdb'`)
- [`archives/libuym_archive/cfg/cfg.d/csrf_protection.pl`](../archives/libuym_archive/cfg/cfg.d/csrf_protection.pl) (`csrf_token_salt => "CHANGEME"`)
- [`archives/libuym_archive/cfg/cfg.d/adminemail.pl`](../archives/libuym_archive/cfg/cfg.d/adminemail.pl) (`admin@localhost`)
- [`archives/libuym_archive/cfg/cfg.d/10_core.pl`](../archives/libuym_archive/cfg/cfg.d/10_core.pl) (`host => 'localhost'`, `securehost => ''`)
- Default admin password (`admin` / `admin123`)

Note that [`entrypoint.sh`](../entrypoint.sh) only writes `10_core.pl`, `database.pl`, and `adminemail.pl` when `10_core.pl` does not exist yet. For production, override these via an untracked `.env` + a `zz_` config loader (or server-side overrides) and reset the admin password with:

```bash
make pass PASSWORD='<strong-password>' EP_USER=admin
```

### B. HTTPS Behind a Reverse Proxy (Preventing Redirect Loops)

EPrints generates absolute URLs (`base_url`, `perl_url`, OAI-PMH, login redirects) from `10_core.pl` and [`lib/cfg.d/20_baseurls.pl`](../lib/cfg.d/20_baseurls.pl).

When terminating TLS at a reverse proxy (Caddy, Nginx, Cloudflare Tunnel, AWS ALB, Railway, or Fly.io):

1. Configure site-wide HTTPS in EPrints (`$c->{host} = undef; $c->{securehost} = 'repository.uym.ac.id'; $c->{secureport} = 443;`).
2. Ensure the internal Apache `<VirtualHost>` receiving traffic from the proxy includes `/opt/eprints3/cfg/apache_ssl/libuym_archive.conf` (which sets `PerlSetVar EPrints_Secure yes` and `PerlTransHandler +EPrints::Apache::Rewrite`).
   - **Why this matters:** In [`perl_lib/EPrints/Apache/Rewrite.pm`](../perl_lib/EPrints/Apache/Rewrite.pm), if `securehost` is set and `EPrints_Secure` is not `"yes"`, EPrints redirects `/cgi/users/home`, `/cgi/register`, and `/cgi/reset_password` to `https://...` repeatedly—causing an **infinite redirect loop**.
3. Run `make apache` after changing hostname or port settings, and `make static` / `make views` so generated HTML uses the `https://` base URL.

### C. Outbound Email (SMTP)

[`lib/cfg.d/email.pl`](../lib/cfg.d/email.pl) defaults to `EPrints::Email::send_mail_via_smtp`. For user registration, password reset, and review notifications to work in production, configure a real SMTP relay (campus mail server, Google Workspace SMTP relay, or Amazon SES) and set a valid `$c->{adminemail}`.

### D. Persistence & Automated Off-Site Backups

Two things hold all irreplaceable campus data:

1. **MariaDB database** (`ep_db` Docker volume or Amazon RDS)
2. **Uploaded documents & config** (`archives/libuym_archive/documents/` and `archives/libuym_archive/cfg/`)

Schedule daily backups on the host using [`Makefile`](../Makefile):

```bash
make backup
```

This creates `backups/db-<timestamp>.sql` and `backups/files-<timestamp>.tar.gz`. Sync `./backups/` off-site daily (for example, to an encrypted Amazon S3 bucket or Backblaze B2) and periodically test restoring onto a fresh container.

---

## 6. Go-Live Verification Checklist

After deploying to your chosen host:

- [ ] `make test` passes inside the container with zero errors.
- [ ] `make subjects`, `make reload`, `make static`, and `make views` have been run.
- [ ] `https://<domain>/` loads with a valid TLS certificate and no mixed-content warnings.
- [ ] `https://<domain>/cgi/users/home` logs in cleanly with no HTTPS redirect loop.
- [ ] Default `admin123` password, `CHANGEME` CSRF salt, and dev DB password are all replaced.
- [ ] Test thesis deposit: upload PDF, approve to live archive, verify download and browse views (`/view/divisions`, `/view/study_programs`, `/view/subjects`).
- [ ] `https://<domain>/cgi/oai2?verb=Identify` reports the `https://<domain>` base URL.
- [ ] `make backup` runs cleanly and copies off-site.
- [ ] Firewall allows only SSH (`22`, ideally key-only/IP-restricted), HTTP (`80`), and HTTPS (`443`).
