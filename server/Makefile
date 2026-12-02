COMPOSE := docker compose

# Defaults for mongo-shell; real values come from the environment if set.
MONGO_USER ?= mithai
MONGO_PASSWORD ?= mithai_secret

# On Windows, run recipes in PowerShell so the same Makefile works without
# Git Bash / grep / awk on PATH. Elsewhere, the default /bin/sh is used.
ifeq ($(OS),Windows_NT)
SHELL := powershell.exe
.SHELLFLAGS := -NoProfile -ExecutionPolicy Bypass -Command
HELP_CMD = Select-String -Path $(firstword $(MAKEFILE_LIST)) -Pattern '^([a-zA-Z_-]+):.*?\#\# (.*)$$' | ForEach-Object { '  {0,-12} {1}' -f $$_.Matches[0].Groups[1].Value, $$_.Matches[0].Groups[2].Value }
ENSURE_ENV = if (-not (Test-Path .env)) { Copy-Item .env.example .env }
else
HELP_CMD = grep -E '^[a-zA-Z_-]+:.*?\#\# ' $(firstword $(MAKEFILE_LIST)) | awk 'BEGIN {FS = ":.*?\#\# "}; {printf "  %-12s %s\n", $$1, $$2}'
ENSURE_ENV = test -f .env || cp .env.example .env
endif

.PHONY: help up down restart build logs ps indexes shell mongo-shell reset-data

help: ## Show available targets
	@$(HELP_CMD)

up: ## Build and start MongoDB + API (detached)
	@$(ENSURE_ENV)
	$(COMPOSE) up -d --build

down: ## Stop containers (data volume is kept)
	$(COMPOSE) down

restart: ## Restart the API container
	$(COMPOSE) restart api

build: ## Rebuild the API image
	$(COMPOSE) build api

logs: ## Tail API logs
	$(COMPOSE) logs -f api

ps: ## Show container status
	$(COMPOSE) ps

indexes: ## Ensure MongoDB indexes inside the API container
	$(COMPOSE) exec api bun run db:indexes

shell: ## Open a shell in the API container
	$(COMPOSE) exec api sh

mongo-shell: ## Open mongosh in the Mongo container
	$(COMPOSE) exec mongo mongosh -u $(MONGO_USER) -p $(MONGO_PASSWORD) --authenticationDatabase admin

reset-data: ## Stop containers AND wipe the Mongo data volume
	$(COMPOSE) down --volumes
