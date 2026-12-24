IMAGE := images/nixos-meshtastic-pi3.img.zst

.PHONY: build image update flash clean help

# Default target.
build image:
	./build.sh

# Bump flake.lock (nixpkgs, nixos-hardware) and rebuild the image.
update:
	./build.sh --update

# Usage: make flash DEVICE=/dev/disk4
flash:
	@test -n "$(DEVICE)" || { echo "usage: make flash DEVICE=/dev/diskN" >&2; exit 2; }
	./flash.sh $(IMAGE) $(DEVICE)

clean:
	rm -rf images

help:
	@printf '%s\n' \
	  'make [build|image]           Build $(IMAGE)' \
	  'make update                  Update flake inputs and rebuild' \
	  'make flash DEVICE=/dev/diskN Flash image to a whole disk (macOS)' \
	  'make clean                   Remove built images'
