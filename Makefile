# LiteLLM Makefile
# Simple Makefile for running tests and basic development tasks

.PHONY: help run test test-unit test-unit-llms test-unit-proxy-guardrails test-unit-proxy-core test-unit-proxy-misc \
	test-unit-integrations test-unit-core-utils test-unit-other test-unit-root \
	test-proxy-unit-a test-proxy-unit-b test-integration test-unit-helm \
	formula-install formula-configure formula-update \
	info lint lint-dev format \
	install-dev install-proxy-dev install-test-deps \
	install-helm-unittest check-circular-imports check-import-safety \
	service-install service-configure service-enable service-start service-stop \
	service-restart service-status service-logs service-uninstall service-wrapper

# Default target
help:
	@echo "Available commands:"
	@echo "  make install-dev        - Install development dependencies"
	@echo "  make install-proxy-dev  - Install proxy development dependencies"
	@echo "  make install-dev-ci     - Install dev dependencies (CI-compatible, pins OpenAI)"
	@echo "  make install-proxy-dev-ci - Install proxy dev dependencies (CI-compatible)"
	@echo "  make install-test-deps  - Install the full local test environment"
	@echo "  make install-helm-unittest - Install helm unittest plugin"
	@echo "  make format             - Apply Black code formatting"
	@echo "  make format-check       - Check Black code formatting (matches CI)"
	@echo "  make lint               - Run all linting (Ruff, MyPy, Black check, circular imports, import safety)"
	@echo "  make lint-ruff          - Run Ruff linting only"
	@echo "  make lint-mypy          - Run MyPy type checking only"
	@echo "  make lint-black         - Check Black formatting (matches CI)"
	@echo "  make check-circular-imports - Check for circular imports"
	@echo "  make check-import-safety - Check import safety"
	@echo "  make test               - Run all tests"
	@echo "  make test-unit          - Run unit tests (tests/test_litellm)"
	@echo "  make test-unit-llms     - Run LLM provider tests (~225 files)"
	@echo "  make test-unit-proxy-guardrails - Run proxy guardrails+mgmt tests (~51 files)"
	@echo "  make test-unit-proxy-core - Run proxy auth+client+db+hooks tests (~52 files)"
	@echo "  make test-unit-proxy-misc - Run proxy misc tests (~77 files)"
	@echo "  make test-unit-integrations - Run integration tests (~60 files)"
	@echo "  make test-unit-core-utils - Run core utils tests (~32 files)"
	@echo "  make test-unit-other    - Run other tests (caching, responses, etc., ~69 files)"
	@echo "  make test-unit-root     - Run root-level tests (~34 files)"
	@echo "  make test-proxy-unit-a  - Run proxy_unit_tests (a-o, ~20 files)"
	@echo "  make test-proxy-unit-b  - Run proxy_unit_tests (p-z, ~28 files)"
	@echo "  make test-integration   - Run integration tests"
	@echo "  make test-unit-helm     - Run helm unit tests"
	@echo "  make run               - Start LiteLLM proxy on port 4000 (set env vars to override defaults)"
	@echo "  make formula-install         - Install Brew formula via local tap"
	@echo "  make formula-configure      - Deploy config + env template to /opt/homebrew/etc/litellm/"
	@echo "  make formula-update V=X.Y.Z - Update Brew formula to version X.Y.Z"
	@echo "  make service-install        - Install systemd service + config (Linux)"
	@echo "  make service-configure      - Deploy config + env template to /etc/litellm/"
	@echo "  make service-wrapper        - Create litellm-wrapper script in /usr/local/bin"
	@echo "  make service-enable         - systemctl enable litellm (start on boot)"
	@echo "  make service-start          - systemctl start litellm"
	@echo "  make service-stop           - systemctl stop litellm"
	@echo "  make service-restart        - systemctl restart litellm"
	@echo "  make service-status         - systemctl status litellm"
	@echo "  make service-logs           - journalctl -u litellm -f (follow logs)"

UV := uv
UV_RUN := $(UV) run --no-sync

# Show info
info:
	@echo "UV: $(UV)"

# Run the LiteLLM proxy server
# Reads from env vars if set, otherwise prompts for input
run:
	@echo "Starting LiteLLM proxy on port 4000..."; \
	\
	LITELLM_MASTER_KEY="$${LITELLM_MASTER_KEY:-}"; \
	if [ -z "$$LITELLM_MASTER_KEY" ]; then \
		printf "LITELLM_MASTER_KEY (required): "; read -r LITELLM_MASTER_KEY; \
	fi; \
	export LITELLM_MASTER_KEY; \
	\
	: $${UI_USERNAME:=admin}; \
	: $${UI_PASSWORD:=admin}; \
	: $${DATABASE_URL:=postgresql://localhost:5432/litellm}; \
	export UI_USERNAME UI_PASSWORD DATABASE_URL; \
	\
	$(UV_RUN) litellm --config config.yaml --port 4000

# Installation targets
install-dev:
	$(UV) sync --frozen

install-proxy-dev:
	$(UV) sync --frozen --group proxy-dev --extra proxy

# CI-compatible installations (matches GitHub workflows exactly)
install-dev-ci:
	$(UV) sync --frozen

install-proxy-dev-ci:
	$(UV) sync --frozen --group proxy-dev --extra proxy

install-test-deps: install-proxy-dev
	$(UV) sync --frozen --all-groups --all-extras
	$(UV_RUN) prisma generate --schema litellm/proxy/schema.prisma

install-helm-unittest:
	helm plugin install https://github.com/helm-unittest/helm-unittest --version v0.4.4 || echo "ignore error if plugin exists"

# Formatting
format: install-dev
	cd litellm && $(UV_RUN) black . && cd ..

format-check: install-dev
	cd litellm && $(UV_RUN) black --check . && cd ..

# Linting targets
lint-ruff: install-dev
	cd litellm && $(UV_RUN) ruff check . && cd ..

# faster linter for developing ...
# inspiration from:
# https://github.com/astral-sh/ruff/discussions/10977
# https://github.com/astral-sh/ruff/discussions/4049
lint-format-changed: install-dev
	@git diff origin/main --unified=0 --no-color -- '*.py' | \
	perl -ne '\
		if (/^diff --git a\/(.*) b\//) { $$file = $$1; } \
		if (/^@@ .* \+(\d+)(?:,(\d+))? @@/) { \
			$$start = $$1; $$count = $$2 || 1; $$end = $$start + $$count - 1; \
			print "$$file:$$start:1-$$end:999\n"; \
		}' | \
		while read range; do \
			file="$${range%%:*}"; \
			lines="$${range#*:}"; \
			echo "Formatting $$file (lines $$lines)"; \
			$(UV_RUN) ruff format --range "$$lines" "$$file"; \
		done

lint-ruff-dev: install-dev
	@tmpfile=$$(mktemp /tmp/ruff-dev.XXXXXX) && \
	cd litellm && \
	($(UV_RUN) ruff check . --output-format=pylint || true) > "$$tmpfile" && \
	$(UV_RUN) diff-quality --violations=pylint "$$tmpfile" --compare-branch=origin/main && \
	cd .. ; \
	rm -f "$$tmpfile"

lint-ruff-FULL-dev: install-dev
	@files=$$(git diff --name-only origin/main -- '*.py'); \
	if [ -n "$$files" ]; then echo "$$files" | xargs $(UV_RUN) ruff check; \
	else echo "No changed .py files to check."; fi

lint-mypy: install-dev
	cd litellm && $(UV_RUN) mypy . --ignore-missing-imports && cd ..

lint-black: format-check

check-circular-imports: install-dev
	cd litellm && $(UV_RUN) python ../tests/documentation_tests/test_circular_imports.py && cd ..

check-import-safety: install-dev
	@$(UV_RUN) python -c "from litellm import *; print('[from litellm import *] OK! no issues!');" || (echo '🚨 import failed, this means you introduced unprotected imports! 🚨'; exit 1)

# Combined linting (matches test-linting.yml workflow)
lint: format-check lint-ruff lint-mypy check-circular-imports check-import-safety

# Faster linting for local development (only checks changed code)
lint-dev: lint-format-changed lint-mypy check-circular-imports check-import-safety

# Testing targets
test: install-test-deps
	$(UV_RUN) pytest tests/

test-unit: install-test-deps
	$(UV_RUN) pytest tests/test_litellm -x -vv -n 4

# Matrix test targets (matching CI workflow groups)
test-unit-llms: install-test-deps
	$(UV_RUN) pytest tests/test_litellm/llms --tb=short -vv -n 4 --durations=20

test-unit-proxy-guardrails: install-test-deps
	$(UV_RUN) pytest tests/test_litellm/proxy/guardrails tests/test_litellm/proxy/management_endpoints tests/test_litellm/proxy/management_helpers --tb=short -vv -n 4 --durations=20

test-unit-proxy-core: install-test-deps
	$(UV_RUN) pytest tests/test_litellm/proxy/auth tests/test_litellm/proxy/client tests/test_litellm/proxy/db tests/test_litellm/proxy/hooks tests/test_litellm/proxy/policy_engine --tb=short -vv -n 4 --durations=20

test-unit-proxy-misc: install-test-deps
	$(UV_RUN) pytest tests/test_litellm/proxy/_experimental tests/test_litellm/proxy/agent_endpoints tests/test_litellm/proxy/anthropic_endpoints tests/test_litellm/proxy/common_utils tests/test_litellm/proxy/discovery_endpoints tests/test_litellm/proxy/experimental tests/test_litellm/proxy/google_endpoints tests/test_litellm/proxy/health_endpoints tests/test_litellm/proxy/image_endpoints tests/test_litellm/proxy/middleware tests/test_litellm/proxy/openai_files_endpoint tests/test_litellm/proxy/pass_through_endpoints tests/test_litellm/proxy/prompts tests/test_litellm/proxy/public_endpoints tests/test_litellm/proxy/response_api_endpoints tests/test_litellm/proxy/spend_tracking tests/test_litellm/proxy/ui_crud_endpoints tests/test_litellm/proxy/vector_store_endpoints tests/test_litellm/proxy/test_*.py --tb=short -vv -n 4 --durations=20

test-unit-integrations: install-test-deps
	$(UV_RUN) pytest tests/test_litellm/integrations --tb=short -vv -n 4 --durations=20

test-unit-core-utils: install-test-deps
	$(UV_RUN) pytest tests/test_litellm/litellm_core_utils --tb=short -vv -n 2 --durations=20

test-unit-other: install-test-deps
	$(UV_RUN) pytest tests/test_litellm/caching tests/test_litellm/responses tests/test_litellm/secret_managers tests/test_litellm/vector_stores tests/test_litellm/a2a_protocol tests/test_litellm/anthropic_interface tests/test_litellm/completion_extras tests/test_litellm/containers tests/test_litellm/enterprise tests/test_litellm/experimental_mcp_client tests/test_litellm/google_genai tests/test_litellm/images tests/test_litellm/interactions tests/test_litellm/passthrough tests/test_litellm/router_strategy tests/test_litellm/router_utils tests/test_litellm/types --tb=short -vv -n 4 --durations=20

test-unit-root: install-test-deps
	$(UV_RUN) pytest tests/test_litellm/test_*.py --tb=short -vv -n 4 --durations=20

# Proxy unit tests (tests/proxy_unit_tests split alphabetically)
test-proxy-unit-a: install-test-deps
	$(UV_RUN) pytest tests/proxy_unit_tests/test_[a-o]*.py --tb=short -vv -n 2 --durations=20

test-proxy-unit-b: install-test-deps
	$(UV_RUN) pytest tests/proxy_unit_tests/test_[p-z]*.py --tb=short -vv -n 2 --durations=20

test-integration: install-test-deps
	$(UV_RUN) pytest tests/ -k "not test_litellm"

test-unit-helm: install-helm-unittest
	helm unittest -f 'tests/*.yaml' deploy/charts/litellm-helm

# LLM Translation testing targets
test-llm-translation: install-test-deps
	@echo "Running LLM translation tests..."
	@python .github/workflows/run_llm_translation_tests.py

test-llm-translation-single: install-test-deps
	@echo "Running single LLM translation test file..."
	@if [ -z "$(FILE)" ]; then echo "Usage: make test-llm-translation-single FILE=test_filename.py"; exit 1; fi
	@mkdir -p test-results
	$(UV_RUN) pytest tests/llm_translation/$(FILE) \
		--junitxml=test-results/junit.xml \
		-v --tb=short --maxfail=100 --timeout=300

test-llm-translation-flush-vcr-cache:

	$(UV_RUN) python tests/_flush_vcr_cache.py

formula-install:
	-brew tap-new --no-git $${USER}/litellm-local >/dev/null 2>&1
	cp Formula/litellm.rb "$$(brew --repo $${USER}/litellm-local)/Formula/litellm.rb"
	-HOMEBREW_NO_SANDBOX=1 brew install $${USER}/litellm-local/litellm 2>&1 | grep -v "dylib\|Failed to fix\|needs to be relinked\|headerpad" || true
	@echo "==> Overlaying local source in editable mode..."
	@BREW_PREFIX=$$(brew --prefix litellm 2>/dev/null); \
	BREW_PY=$${BREW_PREFIX}/libexec/bin/python; \
	if [ -n "$$BREW_PREFIX" ] && [ -x "$$BREW_PY" ]; then \
		uv pip install --python "$$BREW_PY" -e "$(PWD)[proxy]" --no-deps 2>&1 | grep -v "already satisfied" || true; \
		echo "✓ Local source overlaid — brew service now runs LOCAL code"; \
	else \
		echo "⚠ pip install -e skipped (brew venv not found) — you can run 'make formula-dev-overlay' later"; \
	fi
	@CONFIG_DIR="$$(brew --prefix)/etc/litellm"; \
	if [ ! -f "$$CONFIG_DIR/config.yaml" ]; then \
		mkdir -p "$$CONFIG_DIR"; \
		cp Formula/config.example.yaml "$$CONFIG_DIR/config.yaml"; \
		echo "Created default config at $$CONFIG_DIR/config.yaml"; \
		echo "  Edit it with your API keys: vi $$CONFIG_DIR/config.yaml"; \
	fi

# Re-apply editable install overlay after brew upgrade/reinstall
formula-dev-overlay:
	@BREW_PREFIX=$$(brew --prefix litellm 2>/dev/null); \
	if [ -z "$$BREW_PREFIX" ]; then \
		echo "✗ litellm not installed via brew. Run 'make formula-install' first."; \
		exit 1; \
	fi; \
	BREW_PY=$${BREW_PREFIX}/libexec/bin/python; \
	if [ ! -x "$$BREW_PY" ]; then \
		echo "✗ brew venv python not found at $$BREW_PY"; \
		exit 1; \
	fi; \
	echo "Re-overlaying local source in editable mode..."; \
	uv pip install --python "$$BREW_PY" -e "$(PWD)[proxy]" --no-deps 2>&1 | grep -v "already satisfied" || true; \
	echo "✓ Done. Restart service to pick up changes:"; \
	echo "    brew services restart litellm"

formula-dev-restart:
	brew services restart litellm

formula-configure:
	@CONFIG_DIR="$$(brew --prefix)/etc/litellm"; \
	mkdir -p "$$CONFIG_DIR"; \
	cp Formula/config.example.yaml "$$CONFIG_DIR/config.yaml"; \
	echo "Config deployed to $$CONFIG_DIR/config.yaml"; \
	echo "  Edit it: vi $$CONFIG_DIR/config.yaml"; \

# Homebrew Formula management
formula-update:
	@if [ -n "$(V)" ]; then \
		sh scripts/update-litellm-formula.sh "$(V)"; \
	else \
		sh scripts/update-litellm-formula.sh; \
	fi

# ──────────────────────────────────────────────
# Linux systemd service management
# ──────────────────────────────────────────────
SERVICE_FILE ?= deploy/litellm.service
SERVICE_DIR ?= /etc/systemd/system
CONFIG_DIR ?= /etc/litellm
WRAPPER_DIR ?= /usr/local/bin
SERVICE_USER ?= litellm

service-install: service-configure service-wrapper
	@echo "==> Installing systemd service unit..."
	@sudo install -m 644 "$(SERVICE_FILE)" "$(SERVICE_DIR)/litellm.service"
	@sudo systemctl daemon-reload
	@echo "✓ Service unit installed: $(SERVICE_DIR)/litellm.service"
	@echo "  Start it:   sudo systemctl start litellm"
	@echo "  Enable it:  sudo systemctl enable litellm"
	@echo "  Status:     sudo systemctl status litellm"
	@echo "  Logs:       journalctl -u litellm -f"

service-configure:
	@echo "==> Deploying config to $(CONFIG_DIR)/..."
	@sudo install -d -m 755 "$(CONFIG_DIR)"
	@if [ ! -f "$(CONFIG_DIR)/config.yaml" ]; then \
		sudo cp Formula/config.example.yaml "$(CONFIG_DIR)/config.yaml"; \
		echo "Created default config at $(CONFIG_DIR)/config.yaml"; \
		echo "  Edit it: sudo vi $(CONFIG_DIR)/config.yaml"; \
	else \
		echo "  $(CONFIG_DIR)/config.yaml already exists — skipped"; \
	fi
	@if [ ! -f "$(CONFIG_DIR)/env" ]; then \
		sudo sh -c 'printf "%s\n" \
			"# LiteLLM environment variables (sourced by systemd)" \
			"# Uncomment and fill in your values:" \
			"# LITELLM_MASTER_KEY=sk-1234" \
			"# DATABASE_URL=postgresql://localhost:5432/litellm" \
			"# UI_USERNAME=admin" \
			"# UI_PASSWORD=admin" \
			> "$(CONFIG_DIR)/env"'; \
		echo "Created env template at $(CONFIG_DIR)/env"; \
		echo "  Edit it: sudo vi $(CONFIG_DIR)/env"; \
	else \
		echo "  $(CONFIG_DIR)/env already exists — skipped"; \
	fi
	@if ! id "$(SERVICE_USER)" >/dev/null 2>&1; then \
		sudo useradd --system --no-create-home --shell /usr/sbin/nologin "$(SERVICE_USER)"; \
		echo "✓ Created system user: $(SERVICE_USER)"; \
	else \
		echo "  User $(SERVICE_USER) already exists — skipped"; \
	fi
	@sudo install -d -m 755 -o "$(SERVICE_USER)" -g "$(SERVICE_USER)" /var/log/litellm
	@echo "✓ Config directory ready at $(CONFIG_DIR)/"

service-wrapper:
	@echo "==> Creating wrapper script at $(WRAPPER_DIR)/litellm-wrapper..."
	@sudo sh -c 'cat > $(WRAPPER_DIR)/litellm-wrapper <<'"'"'WRAPPER'"'"''
	#!/bin/bash
	set -e

	ENV_FILE="$(CONFIG_DIR)/env"
	if [ -f "$$ENV_FILE" ]; then
		set -a
		source "$$ENV_FILE"
		set +a
	fi

	exec /usr/local/bin/litellm --config $(CONFIG_DIR)/config.yaml --port 4000 "$$@"
	WRAPPER'
	@sudo chmod +x "$(WRAPPER_DIR)/litellm-wrapper"
	@echo "✓ Wrapper script created: $(WRAPPER_DIR)/litellm-wrapper"

service-enable:
	@echo "==> Enabling litellm service (start on boot)..."
	@sudo systemctl enable litellm
	@sudo systemctl daemon-reload

service-start:
	@echo "==> Starting litellm service..."
	@sudo systemctl start litellm
	@sudo systemctl status litellm --no-pager

service-stop:
	@echo "==> Stopping litellm service..."
	@sudo systemctl stop litellm

service-restart:
	@echo "==> Restarting litellm service..."
	@sudo systemctl restart litellm
	@sudo systemctl status litellm --no-pager

service-status:
	@sudo systemctl status litellm --no-pager --lines=20

service-logs:
	@sudo journalctl -u litellm -f -n 50

service-uninstall:
	@echo "==> Stopping and disabling litellm service..."
	@-sudo systemctl stop litellm 2>/dev/null
	@-sudo systemctl disable litellm 2>/dev/null
	@echo "==> Removing service unit..."
	@sudo rm -f "$(SERVICE_DIR)/litellm.service"
	@sudo systemctl daemon-reload
	@echo "  Service unit removed ($(SERVICE_DIR)/litellm.service)"
	@echo "  Config and logs remain at:"
	@echo "    $(CONFIG_DIR)/"
	@echo "    /var/log/litellm/"
	@echo "  Remove them manually: sudo rm -rf $(CONFIG_DIR) /var/log/litellm"
