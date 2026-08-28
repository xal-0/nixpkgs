{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.rayfish;
in
{
  meta.maintainers = [ ];

  options.services.rayfish = {
    enable = lib.mkEnableOption "rayfish, a peer-to-peer mesh VPN";

    package = lib.mkPackageOption pkgs "rayfish" { };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    # The daemon writes its config tree to /etc/rayfish as root:rayfish, falling
    # back to root:root when the group is missing. Create the group declaratively
    # rather than letting `ray up` shell out to groupadd, which cannot work here.
    users.groups.rayfish = { };

    boot.kernelModules = [ "tun" ];

    systemd.services.rayfish = {
      description = "rayfish P2P mesh VPN";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      wantedBy = [ "multi-user.target" ];

      # This is the point of the module: give the daemon the host's own
      # systemctl, resolvectl and nmcli instead of pinning a second systemd and
      # NetworkManager into the package's closure to talk to daemons it does not
      # own. ip and nft are already substituted in-package, but are listed so a
      # new upstream call site does not silently fall back to an empty PATH.
      path = [
        config.systemd.package
        pkgs.iproute2
        pkgs.nftables
      ]
      ++ lib.optional config.networking.networkmanager.enable config.networking.networkmanager.package
      ++ lib.optional config.networking.resolvconf.enable config.networking.resolvconf.package;

      serviceConfig = {
        Type = "simple";
        # Runs as root: creates TUN devices, installs nftables rules, and writes
        # /etc/rayfish with 0600 root:root secrets.
        ExecStart = "${lib.getExe cfg.package} daemon";
        Restart = "on-failure";
        RestartSec = 5;
      };
    };
  };
}
