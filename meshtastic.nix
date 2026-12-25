{ pkgs, lib, ... }:

let
  # LilyGo T-Echo Plus is a complete Meshtastic node (nRF52840 + SX1262). Over
  # USB it exposes its serial phone API, so meshtasticd (which drives a raw
  # SPI/USB LoRa chip) is not used. This bridge owns /dev/ttyACM* and exposes
  # the node as the Meshtastic TCP API on port 4403 for LAN clients.
  meshtasticSerial2Tcp = pkgs.stdenvNoCC.mkDerivation {
    pname = "meshtastic-serial2tcp";
    version = "0.3.0";

    # Static aarch64 Linux release binary (sha256 from the release .sha256 file).
    src = pkgs.fetchurl {
      url = "https://github.com/skrashevich/go-meshtastic-serial2tcp/releases/download/v${meshtasticSerial2Tcp.version}/go-meshtastic-serial2tcp_v${meshtasticSerial2Tcp.version}_linux_arm64";
      hash = "sha256-P5QvEpLd30d0L0r4fc4QFnZWLp4o1Pc8VygJvnp+ayA=";
    };

    dontUnpack = true;
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 $src $out/bin/meshtastic-serial2tcp
      runHook postInstall
    '';

    meta = {
      description = "TCP-to-serial bridge for Meshtastic radios";
      homepage = "https://github.com/skrashevich/go-meshtastic-serial2tcp";
      license = lib.licenses.asl20;
      platforms = [ "aarch64-linux" ];
      mainProgram = "meshtastic-serial2tcp";
    };
  };

  # USB IDs of the LilyGo T-Echo / T-Echo Plus (Adafruit nRF52840 board def).
  techoVendor = "239a";
  techoProduct = "4405";
  techoDevice = "/dev/meshtastic-techo";
in
{
  # Stable device node for the T-Echo Plus; dialout group access; keep
  # ModemManager away from the node's CDC-ACM port.
  services.udev.extraRules = ''
    SUBSYSTEM=="tty", ATTRS{idVendor}=="${techoVendor}", ATTRS{idProduct}=="${techoProduct}", SYMLINK+="meshtastic-techo", GROUP="dialout", MODE="0660", ENV{ID_MM_DEVICE_IGNORE}="1"
  '';

  # NetworkManager pulls ModemManager in by default; it probes ttyACM ports and
  # can interfere with the Meshtastic serial link.
  networking.modemmanager.enable = false;

  users.groups.meshtastic = { };
  users.users.meshtastic = {
    isSystemUser = true;
    group = "meshtastic";
    extraGroups = [ "dialout" ];
    description = "Meshtastic serial-to-TCP bridge";
  };

  systemd.services.meshtastic-serial2tcp = {
    description = "Meshtastic serial-to-TCP bridge (LilyGo T-Echo Plus)";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];

    serviceConfig = {
      ExecStart = "${lib.getExe meshtasticSerial2Tcp} --device ${techoDevice} --baud 115200 --tcp-port 4403 --mdns=false";
      Restart = "always";
      RestartSec = 3;
      User = "meshtastic";
      Group = "meshtastic";
      SupplementaryGroups = [ "dialout" ];
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      # Logs go to the RAM journal (volatile), nothing is written to the SD card.
      StandardOutput = "journal";
      StandardError = "journal";
    };
  };

  networking.firewall.allowedTCPPorts = [ 4403 ];

  # CLI for local checks on the Pi; LAN clients use `meshtastic --host <pi-ip>`.
  environment.systemPackages = [ pkgs.meshtastic ];
}
