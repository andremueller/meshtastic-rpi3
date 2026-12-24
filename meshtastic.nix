{ pkgs, ... }:

{
  # Meshtastic native daemon: runs a node on the Pi and exposes the TCP API on
  # port 4403, so LAN clients can use `meshtastic --host <pi-ip> ...`.
  #
  # Note: /var lives in RAM (read-only SD card), so anything meshtasticd keeps
  # under /var/lib/meshtasticd (e.g. generated node keys) is lost on reboot.
  # Configure a fixed node identity in `settings` if it must stay stable.
  # It needs a LoRa radio the daemon can drive (SPI HAT, or supported USB
  # radio). Set `Lora` to match the board; pinouts are in
  # https://github.com/meshtastic/firmware/tree/develop/bin/config.d
  services.meshtasticd = {
    enable = true;
    port = 4403;
    settings.Lora = {
      Module = "auto";
      # Example for a Waveshare SX1262 LoRa HAT:
      # Module = "sx1262";
      # CS = 21;
      # IRQ = 16;
      # Busy = 20;
      # Reset = 18;
    };
  };

  # USB-serial radios need access to /dev/ttyUSB*.
  users.users.meshtasticd.extraGroups = [ "dialout" "tty" ];

  networking.firewall.allowedTCPPorts = [ 4403 ];

  environment.systemPackages = [ pkgs.meshtastic ];
}
