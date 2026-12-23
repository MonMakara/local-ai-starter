.PHONY: help setup dry-run models doctor up down restart logs update uninstall validate

help: ## Show available commands
	@echo "local-ai-starter — Available Make targets:"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

setup: ## Run interactive guided setup (Linux/macOS)
	@bash ./setup.sh

dry-run: ## Preview hardware detection, ports & models without changing anything
	@bash ./setup.sh --dry-run

models: ## Interactively select, download, or manage AI models
	@bash ./scripts/select-model.sh

doctor: ## Check health, ports, GPU offload & configuration
	@bash ./scripts/doctor.sh

up: ## Start the configured Docker Compose stack
	@docker compose up -d

down: ## Stop the Docker Compose stack (keeps models & chat history)
	@docker compose down

restart: ## Restart services
	@docker compose restart

logs: ## Follow container logs
	@docker compose logs -f --tail=100

update: ## Safely pull latest images and restart
	@bash ./scripts/update.sh

uninstall: ## Remove containers (optionally remove volumes)
	@bash ./scripts/uninstall.sh

validate: ## Validate Compose files, JSON catalog, and shell scripts
	@bash ./scripts/validate.sh
