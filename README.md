# NixOS image for Raspberry Pi 3B+ (meshtastic-pi)

Aarch64 NixOS SD-card image for a Raspberry Pi 3B+ with:

- DHCP on Ethernet/Wi-Fi (NetworkManager)
- terminal/login on HDMI (`console=tty0`, VC4 KMS + framebuffer console)
- **read-only SD card**: `/` is a RAM `tmpfs`, the ext4 partition is mounted
  read-only at `/mnt/sd`, only `/nix/store` is bind-mounted read-only
- `meshtastic` module: shares a LilyGo T-Echo Plus on USB with the LAN on TCP 4403

## Layout

| Path | Purpose |
|---|---|
| `flake.nix`, `flake.lock` | NixOS 26.11 + nixos-hardware Raspberry Pi 3 profile |
| `configuration.nix` | base system (DHCP, HDMI terminal, read-only SD, timezone, Wi-Fi profile) |
| `wifi.env.example` | template for the local `wifi.env` (`WIFI_PSK=...`) |
| `wifi.env` | local-only, git-ignored secret (`WIFI_PSK=...`) for the declarative `KIWIFI3` Wi-Fi profile; `build.sh` stages it with `git add -f` only during a build and unstages it afterwards (the PSK is embedded in the image's Nix store) |
| `meshtastic.nix` | T-Echo Plus USB-to-TCP bridge (`meshtastic-serial2tcp`) + `meshtastic` CLI (imported by `configuration.nix`) |
| `build.sh` | builds the image in an aarch64 Linux podman container |
| `flash.sh` | streams the image to a macOS disk device |
| `inspect.sh` | attaches the image read-only and opens `debugfs` on its ext4 partition |
| `Makefile` | `make` (help), `make prerequisites`, `make build`, `make update`, `make inspect`, `make flash DEVICE=...`, `make clean` |
| `images/` | build output (git-ignored) |

## Requirements (macOS, Apple Silicon)

- local `wifi.env` containing `WIFI_PSK=<wifi password>` (not in git; create from
  the template: `cp wifi.env.example wifi.env && chmod 600 wifi.env`, then edit)
- Homebrew packages `podman`, `zstd`, `e2fsprogs`: run `make prerequisites`
  (alias `make prepare`) to install missing ones; `build.sh` starts the podman
  machine if needed (~10 GB free in the VM's disk for the Nix store)
- `git` (Nix flakes only see files tracked by git; `build.sh` stages the
  config files automatically and stages/unstages the ignored `wifi.env` only
  during the build)
- microSD card of at least 8 GB (image is 3.92 GiB raw, 1.6 GiB compressed)

## Build / update

```sh
make help            # show targets (also the default when running bare `make`)
make prerequisites   # install missing Homebrew packages (podman, zstd, e2fsprogs)
make build           # build images/nixos-meshtastic-pi3.img.zst (alias: make image)
make update          # nix flake update (nixpkgs + nixos-hardware), then rebuild
make clean           # remove images/
```

`images/nixos-meshtastic-pi3.img.zst` is written on every build. The image is
self-contained and immutable; "updating" means rebuilding and reflashing.

Use the cached mainline NixOS kernel (`pkgs.linuxPackages`), not the
nixos-hardware downstream RPi kernel (which is not binary-cached and compiles
for ~20 minutes). Pi 3B+ Ethernet, Wi-Fi, HDMI/VC4 and USB work on mainline.
The nixos-hardware profile still supplies the firmware partition, declarative
`config.txt`, VC4 overlay and kernel params.

## Flash the SD card

Find the card's whole-disk device first:

```sh
diskutil list
```

Use the **whole disk** (e.g. `/dev/disk4`), never a partition (`/dev/disk4s1`).
Unmount it first (`diskutil unmountDisk /dev/disk4`).

### Option A: `flash.sh` / `make flash` (streaming, no extra disk space)

```sh
./flash.sh images/nixos-meshtastic-pi3.img.zst /dev/disk4
# or
make flash DEVICE=/dev/disk4
```

The script prints `diskutil info`, requires typing `YES`, unmounts the disk and
streams `zstd -dc` into `/dev/rdiskN` with `sudo dd bs=4m`. Needs `zstd`
(Homebrew). To do it manually:

```sh
diskutil unmountDisk /dev/disk4
zstd -dc images/nixos-meshtastic-pi3.img.zst | sudo dd of=/dev/rdisk4 bs=4m
sync
diskutil eject /dev/disk4
```

### Option B: Balena Etcher (GUI)

Etcher does not reliably accept `.img.zst` directly. Decompress first
(needs ~3.5 GB free):

```sh
zstd -d images/nixos-meshtastic-pi3.img.zst -o nixos-meshtastic-pi3.img
```

Then in Etcher: **Flash from file** → select `nixos-meshtastic-pi3.img` →
select the SD card → **Flash**. Verify the target device in Etcher before
confirming; everything on it is erased.

Other GUI tools that accept a raw `.img` (after decompression) work too:
Raspberry Pi Imager ("Use custom image"), balenaEtcher, or `dd` above.

## Inspect the image (read-only, no mount)

macOS cannot mount ext4, so `make inspect` decompresses the image (about 4 GB
temporary space), attaches it read-only (`diskutil image attach --readOnly
--noMount`), and opens `e2fsprogs` `debugfs` directly on the ext4 partition:

```sh
make inspect
```

At the `debugfs:` prompt, for example:

```text
ls -l /
ls -l /nix/store
ls -l /boot
dump /nix/store/<path> /tmp/file
quit
```

The ext4 partition contains essentially `/nix/store` (`/etc`, `/var`, `/home`
are generated at boot on tmpfs, so there is no `/etc/fstab` in the image).
`debugfs` opens the partition read-only; the image file is never modified and
everything is detached/cleaned up on exit. The FAT firmware partition
(`FIRMWARE`, containing `config.txt` and `u-boot.bin`) is not mounted by the
script; it can be mounted read-only on macOS from the attached image with
`diskutil mount readOnly /dev/diskNs1` if needed.

## Wi-Fi and USB Wi-Fi adapters (metal enclosure)

The built-in Wi-Fi of the Pi 3B+ (`brcmfmac`) works, but a metal enclosure
attenuates it heavily. An external USB Wi-Fi adapter is supported out of the
box by this image: the mainline 6.18.70 kernel contains the drivers listed
below as modules, `hardware.enableRedistributableFirmware = true` already
installs the matching firmware (`rtw88/rtw8822b_fw.bin.zst`,
`rtw88/rtw8821a_fw.bin.zst`, `mt7601u.bin.zst`, `rt2870.bin.zst`), udev
autoloads them by USB ID, and NetworkManager manages the resulting `wl*`
interface like the built-in one. No kernel options or out-of-tree drivers are
needed.

### Recommendations (≤ 20 €, external antenna, mainline Linux drivers)

The Amazon short link `https://amzn.eu/d/0hJDmnw5` resolves to the
**TP-Link Archer T3U Plus** (ASIN B0859M539M). Prices are approximate snapshots
from German price comparisons (December 2026); check the USB ID/chipset before
buying, as vendors sometimes revise hardware.

| Adapter | Chipset / USB ID | Driver in this image | Bands / class | Antenna | Price approx. | Notes |
|---|---|---|---|---|---|---|
| **TP-Link Archer T3U Plus** (your link) | Realtek RTL8822BU, `2357:0138` | `rtw88_8822bu` (+ `rtw88_core`, `rtw88_usb`) | 2.4 + 5 GHz, AC1300 | 2 external | 16–19 € | Works with the in-kernel `rtw88` driver since kernel 6.12; USB 3.0 stick, runs at USB 2.0 speed on the Pi |
| **TP-Link Archer T2U Plus** | Realtek RTL8821AU, `2357:0120` | `rtw88_8821au` | 2.4 + 5 GHz, AC600 | 1 × 5 dBi external | 14–17 € | Cheaper dual-band alternative; USB 2.0, fits the Pi's USB 2.0 ports |
| **EDUP EP-MS8551** or generic MT7601U stick | MediaTek MT7601U, typically `148f:7601` | `mt7601u` | 2.4 GHz only, N150 | 6 dBi external | 9–12 € | Cheapest sensible option; managed mode only (no AP mode), 2.4 GHz has better wall/metal penetration |
| **Generic Ralink RT5370** stick with RP-SMA antenna (e.g. Olimex MOD-WIFI-R5370-ANT) | Ralink RT5370, `148f:5370` | `rt2800usb` | 2.4 GHz only, N150 | external RP-SMA (replaceable) | 8–15 € | Very mature mainline driver; supports AP/monitor mode too; 2.4 GHz only |

Recommendation:

- Best match for the linked adapter: **Archer T3U Plus** — dual-band, two
  external antennas, in-kernel `rtw88_8822bu`, under 20 €. On the Pi 3B+ the
  USB 2.0 bus limits real throughput (roughly 100–200 Mbit/s); 5 GHz helps with
  crowded 2.4 GHz air, 2.4 GHz helps with range through the metal enclosure.
- Cheapest dual-band alternative: **Archer T2U Plus**.
- Cheapest usable option if 2.4 GHz suffices: **MT7601U** or **RT5370** stick
  with external antenna.

Avoid adapters that need out-of-tree Realtek DKMS drivers (many cheap AC600 /
AC1200 no-name sticks, e.g. RTL8188FU or Realtek Wi-Fi+Bluetooth combo chips):
they are not part of this image's kernel and are fragile on NixOS/ARM.

Practical notes for the metal enclosure:

- Use a short USB extension cable and place the adapter/antenna outside the
  enclosure; a stick plugged directly into the case is still shielded.
- The Pi's USB ports share power and USB 2.0 bandwidth; use a good 5 V/2.5 A
  supply (or a powered hub for high-power adapters). A USB 3.0 adapter such as
  the T3U Plus negotiates USB 2.0 and works fine.
- Verify the chipset after plugging in with `lsusb` and
  `journalctl -k | grep -iE 'rtw|mt76|usb.*new'`; find the interface with
  `ip -br link` / `nmcli device`.
- NetworkManager treats both built-in and USB Wi-Fi as regular Wi-Fi devices.
  The existing `KIWIFI3` profile is not bound to an interface, so it can use
  either; to force the external adapter set
  `connection.interface-name = "wlan1";` (name may vary, check first) inside
  the profile, or disable the internal Wi-Fi in `config.txt` with
  `dtoverlay=disable-wifi` once the USB adapter works.

### Adding another Wi-Fi network (second SSID)

Add another profile under `networking.networkmanager.ensureProfiles.profiles`
in `configuration.nix` and its PSK to the local `wifi.env`:

```nix
# in wifi.env:  WIFI_PSK_ALT=your-other-password

profiles.other = {
  connection = {
    id = "OTHER-SSID";
    type = "wifi";
    autoconnect = true;
    # Optional: prefer this network over KIWIFI3:
    # autoconnect-priority = 10;
  };
  wifi = {
    mode = "infrastructure";
    ssid = "OTHER-SSID";
  };
  wifi-security = {
    key-mgmt = "wpa-psk";
    psk = "$WIFI_PSK_ALT";
  };
  ipv4.method = "auto";
  ipv6.method = "auto";
};
```

`environmentFiles = [ ./wifi.env ]` already applies to all profiles; rebuild
with `make build` and reflash. The PSK stays out of git (only `wifi.env` is
ignored; `wifi.env.example` is the tracked template).

## First boot

1. Insert the card, connect Ethernet (optional) and an HDMI monitor; power up.
2. Kernel boot logs and a login prompt appear on the HDMI terminal (`tty1`).
3. Login as `root` with password `nixos`.
4. Ethernet gets a DHCP lease automatically; the declarative `KIWIFI3` Wi-Fi
   profile from `configuration.nix`/`wifi.env` also connects automatically.

### SSH

OpenSSH is enabled on port 22 with `PermitRootLogin = "yes"` and password
authentication, using the same `root` / `nixos` credentials as the HDMI
console (TCP 22 is opened in the firewall automatically):

```sh
ssh root@<pi-ip>
```

The SSH host keys are generated in RAM (`/etc/ssh` on tmpfs) at every boot, so
the server host key changes after each reboot. Ignore/clear the known_hosts
warning with:

```sh
ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@<pi-ip>
```

Change the root password declaratively (see below) for anything beyond a
trusted LAN.

Because the SD card is read-only:

- changes to `/etc`, `/var`, `/home`, `/root` live in RAM and are lost on
  reboot (e.g. Wi-Fi profiles created with `nmtui`, a password changed with
  `passwd`);
- `nixos-rebuild` is not available on the Pi (`nix.enable = false`,
  `system.switch.enable = false`);
- timezone (`time.timeZone`), Wi-Fi (`networking.networkmanager.ensureProfiles`
  with PSK from `wifi.env`), root password (`users.users.root.hashedPassword`)
  and packages are set declaratively in `configuration.nix`; edit, run
  `make build`, and reflash;
- the root password reverts to the configured `users.users.root.initialPassword`
  every boot.

## Meshtastic: LilyGo T-Echo Plus over USB

The T-Echo Plus is a complete Meshtastic node (nRF52840 + SX1262); it runs the
firmware itself and exposes the Meshtastic serial phone API over USB. It has
no Wi-Fi, so `meshtastic.nix` installs
[`go-meshtastic-serial2tcp`](https://github.com/skrashevich/go-meshtastic-serial2tcp)
(v0.3.0, static aarch64 binary pinned by sha256) to share that serial port over
TCP on the LAN. `meshtasticd` is **not** used — it drives a raw SPI/USB LoRa
chip (e.g. MeshStick), not a finished node.

What the module sets up:

- udev rule matching the T-Echo USB ID `239a:4405`: creates the stable symlink
  `/dev/meshtastic-techo`, grants group `dialout` (0660), and sets
  `ID_MM_DEVICE_IGNORE=1`.
- `networking.modemmanager.enable = false` (NetworkManager enables ModemManager
  by default, and it probes `ttyACM*` ports).
- `meshtastic-serial2tcp` systemd service owned by the `meshtastic` user:
  reads `/dev/meshtastic-techo` at 115200 baud, listens on `0.0.0.0:4403`,
  mDNS disabled, restarts on failure and waits for the USB device.
- Firewall opens TCP 4403; `meshtastic` CLI installed for local checks.

LAN clients can then use the node:

```sh
meshtastic --host <pi-ip> --info
```

Notes:

- Node identity, channels and keys live on the T-Echo itself, so the read-only
  SD card loses nothing; the bridge keeps no state.
- Plug the T-Echo into the Pi with a data-capable USB cable. Check the link on
  the Pi with `ls -l /dev/meshtastic-techo` and
  `journalctl -u meshtastic-serial2tcp`.
- If the T-Echo's USB ID differs, adjust `techoVendor`/`techoProduct` in
  `meshtastic.nix` (verify with `lsusb`).
- `meshtastic --port /dev/meshtastic-techo --info` works directly on the Pi
  only while the bridge is stopped (the serial port has one owner).
