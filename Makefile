IMAGE := images/nixos-meshtastic-pi3.img.zst

.PHONY: build image update flash clean help

build image: ## Build the SD card image (images/nixos-meshtastic-pi3.img.zst)
	./build.sh

update: ## Update flake inputs (nixpkgs, nixos-hardware) and rebuild the image
	./build.sh --update

flash: ## Flash image to a whole disk (usage: make flash DEVICE=/dev/diskN)
	@test -n "$(DEVICE)" || { echo "usage: make flash DEVICE=/dev/diskN" >&2; exit 2; }
	./flash.sh $(IMAGE) $(DEVICE)

clean: ## Remove built images
	rm -rf images

help: ## Show this help
	@awk 'BEGIN {FS = "## "} /^[a-zA-Z_ -]+:.*## / {split($$1, t, ":"); printf "  \033[36m%-12s\033[0m %s\n", t[1], $$2}' $(MAKEFILE_LIST)

.DEFAULT_GOAL := help
