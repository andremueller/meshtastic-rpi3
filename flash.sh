#!/usr/bin/env bash
# Flash a compressed NixOS SD image to a whole-disk device on macOS.
# Usage: ./flash.sh images/nixos-meshtastic-pi3.img.zst /dev/disk4
set -euo pipefail
cd "$(dirname "$0")"

image="${1:-}"
device="${2:-}"
if [[ -z "$image" || -z "$device" ]]; then
  echo "usage: $0 <image.img.zst> <whole disk, e.g. /dev/disk4>" >&2
  exit 2
fi
[[ -f "$image" ]] || { echo "no such image: $image" >&2; exit 1; }
[[ "$device" =~ ^/dev/disk[0-9]+$ ]] || {
  echo "device must be a whole disk like /dev/disk4 (see: diskutil list)" >&2
  exit 1
}
command -v zstd >/dev/null || { echo "zstd not found (brew install zstd)" >&2; exit 1; }

diskutil info "$device" | grep -E 'Device / Media Name|Disk Size|Partition Map|Content' || true
read -r -p "This ERASES $device. Type YES to continue: " answer
[[ "$answer" == "YES" ]] || { echo "aborted"; exit 1; }

diskutil unmountDisk "$device"
zstd -dc "$image" | sudo dd of="/dev/r${device#/dev/}" bs=4m
sync
echo "done. Eject with: diskutil eject $device"
