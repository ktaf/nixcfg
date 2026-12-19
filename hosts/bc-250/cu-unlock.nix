{ inputs, pkgs, ... }:

let
  cuManager = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.bc250-cu-live-manager;
in
{
  environment.systemPackages = [ cuManager ];

  systemd.services.bc250-40cu-unlock = {
    description = "Prepare BC-250 8-core unlock and enable 40-CU runtime dispatch";
    wantedBy = [ "multi-user.target" ];
    restartIfChanged = false;
    wants = [ "systemd-udev-settle.service" ];
    after = [ "systemd-udev-settle.service" ];
    before = [
      "systemd-user-sessions.service"
      "cyan-skillfish-governor-smu.service"
    ];
    serviceConfig = {
      Type = "oneshot";
      # The CPU unlock takes effect on the next warm reboot. Keep the GPU independent.
      ExecStartPre = "-${cuManager}/bin/bc250-cu-live-manager --yes cpu-unlock";
      ExecStart = "${cuManager}/bin/bc250-cu-live-manager --yes enable all";
      RemainAfterExit = true;
      TimeoutStartSec = 60;
    };
  };

  specialisation."24cu".configuration = {
    system.nixos.tags = [ "24cu" ];
    systemd.services.bc250-40cu-unlock.enable = false;
  };
}
