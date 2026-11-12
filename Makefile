# EPrints 3.4.7 — Docker development helpers
#
# Thin wrapper around docker compose so the team has one set of commands.
# Every target is safe to run repeatedly; raw `docker compose` still works.
#
SHELL := /bin/bash
COMPOSE ?= docker compose
SERVICE ?= app
ARCHIVE ?= libuym_archive
DB_NAME ?= libuym_db

# Run a command inside the app container as the eprints user.
# (epadmin refuses to run as root, so everything goes through su eprints.)
run = $(COMPOSE) exec -T $(SERVICE) su eprints -c "cd /opt/eprints3 && $(1)"

.DEFAULT_GOAL := help
.PHONY: help up down restart build rebuild logs ps shell wait \
        reload update subjects static views abstracts citations apache test \
        indexer pass db reset dev-on dev-off embargo backup

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | \
	  awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

## Containers ---------------------------------------------------------------

up: ## Build if needed and start app + db
	$(COMPOSE) up -d
	@echo "EPrints will be ready at http://localhost in ~30s (make logs to watch)"

down: ## Stop containers, keep the database
	$(COMPOSE) down

restart: ## Restart the app (needed after perl_lib changes)
	$(COMPOSE) restart $(SERVICE)

build: ## Rebuild the image
	$(COMPOSE) build

rebuild: ## Rebuild the image from scratch
	$(COMPOSE) build --no-cache

logs: ## Follow app logs
	$(COMPOSE) logs -f $(SERVICE)

ps: ## Show container status
	$(COMPOSE) ps

shell: ## Open a bash shell in the app container
	$(COMPOSE) exec $(SERVICE) bash

wait: ## Wait until EPrints responds
	@until $(COMPOSE) exec -T $(SERVICE) su eprints -c \
	  "cd /opt/eprints3 && bin/epadmin test $(ARCHIVE)" >/dev/null 2>&1; do \
	  sleep 3; \
	done
	@echo "EPrints is ready."

## Apply changes ------------------------------------------------------------

reload: ## Apply cfg.d / phrases / templates / workflow changes
	$(call run,bin/epadmin reload $(ARCHIVE))

update: ## Update DB columns after adding metadata fields
	$(call run,bin/epadmin update $(ARCHIVE))

subjects: ## Import the subject tree from cfg/subjects (replaces the tree)
	$(call run,bin/import_subjects --force $(ARCHIVE))

static: ## Regenerate static pages (.xpage, homepage, images)
	$(call run,bin/generate_static $(ARCHIVE))

views: ## Regenerate browse views
	$(call run,bin/generate_views $(ARCHIVE))

abstracts: ## Mark all abstract pages for regeneration
	$(call run,bin/epadmin refresh_abstracts $(ARCHIVE))

citations: ## Refresh cached citations
	$(call run,bin/epadmin refresh_citations $(ARCHIVE))

apache: ## Regenerate Apache config after host/port change
	$(call run,bin/generate_apacheconf --replace $(ARCHIVE))
	$(COMPOSE) exec $(SERVICE) apache2ctl -k restart

embargo: ## Lift expired document embargoes (also runs daily in the container)
	$(call run,bin/lift_embargos $(ARCHIVE))

backup: ## Dump the database and archive files into ./backups/
	@mkdir -p backups
	@ts=$$(date +%Y%m%d-%H%M%S); \
	  $(COMPOSE) exec -T db sh -c 'mariadb-dump -uroot -p"$$MARIADB_ROOT_PASSWORD" --single-transaction --routines --triggers $(DB_NAME)' > backups/db-$$ts.sql && \
	  tar -czf backups/files-$$ts.tar.gz -C archives $(ARCHIVE)/documents $(ARCHIVE)/cfg && \
	  echo "Backup written: backups/db-$$ts.sql backups/files-$$ts.tar.gz"

## Checks and utilities -----------------------------------------------------

test: ## Sanity-check the repository config
	$(call run,bin/epadmin test $(ARCHIVE))

indexer: ## Show indexer status
	$(call run,bin/indexer status)

pass: ## Reset a password: make pass PASSWORD=newpass [EP_USER=admin]
	@test -n "$(PASSWORD)" || { echo "Usage: make pass PASSWORD=... [EP_USER=admin]"; exit 1; }
	$(COMPOSE) exec -T $(SERVICE) su eprints -c \
	  "perl /var/shared/reset_admin_password.pl '$(PASSWORD)' $(or $(EP_USER),admin)"

db: ## Open a MariaDB shell
	$(COMPOSE) exec db sh -c 'mariadb -uroot -p"$$MARIADB_ROOT_PASSWORD" $(DB_NAME)'

reset: ## DESTROY the database and start fresh (asks first)
	@read -p "This deletes the database. Continue? [y/N] " a; \
	  [ "$$a" = y ] || { echo "Aborted."; exit 1; }
	$(COMPOSE) down -v
	$(COMPOSE) up -d

## Development mode ---------------------------------------------------------

dev-on: ## Reload config on every request (fast local dev)
	$(call run,bin/epadmin set_developer_mode $(ARCHIVE) on)

dev-off: ## Turn developer mode off
	$(call run,bin/epadmin set_developer_mode $(ARCHIVE) off)
