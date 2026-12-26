#!/usr/bin/env bash
# Inspect a built SD image read-only on macOS with e2fsprogs debugfs.
# macOS cannot mount ext4, so the image is attached read-only and debugfs
# opens the ext4 partition directly.
# Usage: ./inspect.sh [image.img | image.img.zst]
set -euo pipefail
cd "$(dirname "$0")"

IMAGE="${1:-images/nixos-meshtastic-pi3.img.zst}"
[[ -f "$IMAGE" ]] || { echo "no such image: $IMAGE" >&2; exit 1; }

for c in diskutil zstd; do
  command -v "$c" >/dev/null || { echo "error: $c not found" >&2; exit 1; }
done

DEBUGFS="$(command -v debugfs || true)"
if [[ -z "$DEBUGFS" ]] && command -v brew >/dev/null; then
  DEBUGFS="$(brew --prefix e2fsprogs 2>/dev/null || true)/sbin/debugfs"
fi
if [[ -z "$DEBUGFS" || ! -x "$DEBUGFS" ]]; then
  echo "error: debugfs not found; run 'make prerequisites' (or 'brew install e2fsprogs')" >&2
  exit 1
fi

tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/meshtastic-inspect.XXXXXX")"
disk=""
cleanup() {
  if [[ -n "$disk" ]]; then
    diskutil eject "$disk" >/dev/null 2>&1 || true
  fi
  rm -rf "$tmpdir"
}
trap cleanup EXIT

img="$IMAGE"
case "$IMAGE" in
  *.zst)
    img="$tmpdir/pi3.img"
    echo "Decompressing $IMAGE (about 4 GB temporary space) ..."
    zstd -dc "$IMAGE" > "$img"
    ;;
esac

echo "Attaching $img read-only ..."
if attach_out=$(diskutil image attach --readOnly --noMount "$img" 2>/dev/null); then
  :
else
  attach_out=$(hdiutil attach -readonly -nomount -imagekey diskimage-class=CRawDiskImage "$img")
fi
printf '%s\n' "$attach_out"

disk="$(printf '%s\n' "$attach_out" | awk '/^\/dev\/disk[0-9]+[[:space:]]/ {print $1; exit}')"
[[ -n "$disk" ]] || { echo "error: could not determine attached disk" >&2; exit 1; }
disk="${disk%/}"

# The NixOS SD image has a FAT firmware partition and a Linux (ext4) partition.
part="$(printf '%s\n' "$attach_out" | awk '$2 == "Linux" {print $1; exit}')"
if [[ -z "$part" ]]; then
  part="${disk}s2"
fi
[[ -b "$part" ]] || { echo "error: ext4 partition not found ($part)" >&2; exit 1; }

cat <<EOF

Read-only ext4 inspection of $part via debugfs (the image is attached read-only).
Useful debugfs commands:
  ls -l /            ls -l /nix/store          ls -l /boot
  dump <file> <local-file>                     quit
(/etc, /var and /home are generated at boot on tmpfs, not stored here.)

EOF

"$DEBUGFS" "$part"
