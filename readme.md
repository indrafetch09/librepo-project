# librepo-project

`librepo-project` is the Universitas Yatsi Madani institutional repository built on [EPrints 3.4.7](https://www.eprints.org/) with a Docker Compose stack (Apache + `mod_perl` and MariaDB 11.8).

## Installation

Use [Docker](https://docs.docker.com/get-docker/) and `make` to build and start the repository locally.

```bash
git clone <repository-url>
cd librepo-project
make up
make wait
```

Once ready, open `http://localhost` (default local admin account: `admin` / `admin123`).

## Usage

```bash
# Reload configuration, phrases, templates, and workflows
make reload

# Rebuild static pages, CSS, and JS bundles
make static

# Restart the app container (required after Perl module changes)
make restart

# Regenerate browse views and refresh record summary pages
make views
make abstracts

# Run the repository sanity check
make test

# Follow application logs or stop containers
make logs
make down
```

All site customizations live under [`archives/libuym_archive/cfg/`](archives/libuym_archive/cfg/). For detailed guides, see [`docs/frontend-architecture.md`](docs/frontend-architecture.md) and [`docs/editing-backend.md`](docs/editing-backend.md).

## Contributing

Pull requests are welcome. For major changes, please open an issue first to discuss what you would like to change.

Please make sure to run `make test` and verify affected pages in the browser as appropriate.

## License

[GPL-3.0](https://www.gnu.org/licenses/gpl-3.0.html) (EPrints 3.4)
