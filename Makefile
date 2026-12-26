IMAGE := images/nixos-meshtastic-pi3.img.zst
BREW_PACKAGES := podman zstd e2fsprogs

.PHONY: build image update prerequisites prepare inspect flash clean help

build image: ## Build the SD card image (images/nixos-meshtastic-pi3.img.zst)
	./build.sh

update: ## Update flake inputs (nixpkgs, nixos-hardware) and rebuild the image
	./build.sh --update

prerequisites: ## Install required Homebrew packages (podman, zstd, e2fsprogs)
	@command -v brew >/dev/null || { echo "Homebrew not found: https://brew.sh" >&2; exit 1; }
	@missing=""; for p in $(BREW_PACKAGES); do brew list --formula "$$p" >/dev/null 2>&1 || missing="$$missing $$p"; done; \
	if [ -z "$$missing" ]; then \
	  echo "Homebrew packages installed: $(BREW_PACKAGES)"; \
	else \
	  echo "Installing:$$missing"; brew install $$missing; \
	fi

prepare: prerequisites

inspect: ## Inspect the image read-only with debugfs (interactive, no mount)
	./inspect.sh $(IMAGE)

flash: ## Flash image to a whole disk (usage: make flash DEVICE=/dev/diskN)
	@test -n "$(DEVICE)" || { echo "usage: make flash DEVICE=/dev/diskN" >&2; exit 2; }
	./flash.sh $(IMAGE) $(DEVICE)

clean: ## Remove built images
	rm -rf images

help: ## Show this help
	@awk 'BEGIN {FS = "## "} /^[a-zA-Z_ -]+:.*## / {split($$1, t, ":"); printf "  \033[36m%-14s\033[0m %s\n", t[1], $$2}' $(MAKEFILE_LIST)

.DEFAULT_GOAL := help
