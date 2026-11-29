# Zdots - Agent & System Management Makefile
SHELL := /bin/sh
ZDOTDIR ?= $(HOME)/.config/zsh

.PHONY: bootstrap update-local check check-fast test docs-contract docs-coverage typecheck flag-audit docs-diagrams health bench upgrade upgrade-dry map search refactor context tags stats ci-up ci-down ci-status ci-run ci-clean ctx-status

# ------------------------------------------------------------------------------
# CORE & VALIDATION
# ------------------------------------------------------------------------------
bootstrap:
	$(ZDOTDIR)/bin/bootstrap

update-local:
	$(ZDOTDIR)/bin/zdots-update-local

# Shell integrity: zsh syntax, bats suite, shellcheck, startup timing
check:
	$(ZDOTDIR)/bin/check

check-fast:
	ZDOTS_CHECK_SKIP_EXTERNAL=1 $(ZDOTDIR)/bin/check

# Bats test suite only — fast, no service checks, no startup timing
test:
	bats $(ZDOTDIR)/tests/

docs-contract:
	bats $(ZDOTDIR)/tests/docs_contract.bats

# YARD coverage of lib/: what's undocumented, then the floor check
# (docs/generated/yard-coverage-baseline.txt; raise it as coverage rises).
docs-coverage:
	@cd $(ZDOTDIR) && BUNDLE_GEMFILE=$(ZDOTDIR)/Gemfile bundle exec yard stats --list-undoc
	bats $(ZDOTDIR)/tests/yard_docs.bats

# RBS: validate sig/, run the contracts under RBS runtime checks, report which
# lib/ classes and modules lack signatures, then the floor check
# (docs/generated/rbs-coverage-baseline.txt; raise it as signatures are added).
typecheck:
	$(ZDOTDIR)/libexec/zdots-typecheck --coverage
	bats $(ZDOTDIR)/tests/typecheck.bats

flag-audit:
	bats $(ZDOTDIR)/tests/flag_audit.bats

# Machine-validate all Mermaid and D2/Graphviz diagrams in the repo.
# Skips gracefully if mmdc or d2 is absent (CI without Chrome/d2 will not hard-fail).
# Do NOT wire into `check` — that is an operator coordination decision (AGENTS.md §5).
docs-diagrams:
	bats $(ZDOTDIR)/tests/d2_diagrams.bats $(ZDOTDIR)/tests/mermaid_diagrams.bats

# Unified coverage report (Ruby via SimpleCov, Shell via kcov)
coverage:
	@echo "==> Running Ruby coverage (SimpleCov)..."
	@BUNDLE_GEMFILE=$(ZDOTDIR)/Gemfile bundle exec rspec
	@if command -v kcov >/dev/null 2>&1; then \
		echo "==> Running Shell coverage (kcov)..."; \
		mkdir -p coverage/bats; \
		kcov --include-path=$(ZDOTDIR)/bin,$(ZDOTDIR)/conf.d,$(ZDOTDIR)/functions,$(ZDOTDIR)/lib coverage/bats bats $(ZDOTDIR)/tests/*.bats; \
		echo "Shell coverage: coverage/bats/index.html"; \
	else \
		echo "Warning: kcov not found, skipping shell coverage."; \
	fi
	@echo "Ruby coverage: coverage/index.html"

# Quality Control: Linting & Security
lint:
	@echo "==> Auditing Ruby dependencies..."
	@BUNDLE_GEMFILE=$(ZDOTDIR)/Gemfile bundle exec bundle-audit check --update
	@echo "==> Linting Ruby (RuboCop)..."
	@BUNDLE_GEMFILE=$(ZDOTDIR)/Gemfile bundle exec rubocop
	@echo "==> Linting GHA Workflows (actionlint)..."
	@actionlint
	@echo "==> Linting Shell (shellcheck)..."
	@$(ZDOTDIR)/bin/check
	@echo "==> Quality Check: OK"

# Platform health: services, AI integration, disk (zdots-ctl check)
health:	$(ZDOTDIR)/bin/zdots-ctl check

ctx-status:
	$(ZDOTDIR)/bin/zdots-ctx status

bench:
	@for i in 1 2 3 4 5; do \
	        echo "run $$i"; \
	        /usr/bin/time -p env ZDOTDIR="$(ZDOTDIR)" HOME="$(HOME)" zsh -i -c exit >/dev/null; \
	done

# ------------------------------------------------------------------------------
# LOCAL CI (Colima + act)
# ------------------------------------------------------------------------------
ci-up:
	$(ZDOTDIR)/bin/local-ci up

ci-down:
	$(ZDOTDIR)/bin/local-ci down

ci-status:
	$(ZDOTDIR)/bin/local-ci status

ci-run:
	$(ZDOTDIR)/bin/local-ci run $(ARGS)

ci-clean:
	$(ZDOTDIR)/bin/local-ci clean

upgrade:

	ZDOTDIR="$(ZDOTDIR)" zsh -i -c upgrade

upgrade-dry:
	ZDOTDIR="$(ZDOTDIR)" ZDOTS_UPGRADE_DRY_RUN=1 zsh -i -c upgrade

# ------------------------------------------------------------------------------
# AGENT API (Standardized entry points for AI interactions)
# ------------------------------------------------------------------------------

# High-signal directory map (ignores noise)
map:
	@eza --tree --level=2 --icons --group-directories-first --ignore-glob=".git|node_modules|.iterm2"

# Project stats (languages, LOC)
stats:
	@tokei

# Structural search (requires sg/ast-grep)
search:
	@if [ -z "$(QUERY)" ]; then echo "Usage: make search QUERY='pattern'"; exit 1; fi
	@sg -p "$(QUERY)"

# Safe find-and-replace (requires sd)
# Usage: make refactor OLD='foo' NEW='bar'
refactor:
	@if [ -z "$(OLD)" ] || [ -z "$(NEW)" ]; then echo "Usage: make refactor OLD='foo' NEW='bar'"; exit 1; fi
	@fd -t f -X sd "$(OLD)" "$(NEW)"

# High-density context packing for LLM (requires repomix)
context:
	@repomix --output .project-context.md --ignore ".git,node_modules,assets,.iterm2"
	@echo "Context packed to .project-context.md"

# Symbol indexing
tags:
	@ctags -R --exclude=.git --exclude=node_modules .
	@echo "Tags file generated"

# CHANGELOG generation from conventional commits (requires git-cliff)
changelog:
	@git-cliff --output CHANGELOG.md
	@echo "CHANGELOG.md updated"

changelog-preview:
	@git-cliff --unreleased
