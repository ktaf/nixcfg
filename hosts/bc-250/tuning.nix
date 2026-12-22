{ config, pkgs, ... }:

let
  bc250AcpiFix = pkgs.fetchFromGitHub {
    owner = "ktaf";
    repo = "bc250-acpi-fix";
    rev = "a5e493926dca3e15c65c1cac6678e38d16b861e9";
    hash = "sha256-s47HVcqAn+gQjdr7X/BZtShcsTRwU5Y53QIFrBd8TXg=";
  };
  # P-state table and corrected firmware C-state table, compiled from source.
  bc250AcpiOverride = pkgs.runCommand "bc250-acpi-override.cpio"
    {
      nativeBuildInputs = [ pkgs.cpio pkgs.acpica-tools ];
    } ''
    mkdir -p kernel/firmware/acpi
    iasl -p kernel/firmware/acpi/SSDT-PST ${bc250AcpiFix}/SSDT-PST.dsl
    iasl -p kernel/firmware/acpi/SSDT-CST ${bc250AcpiFix}/SSDT-CST.dsl
    find kernel -exec touch -h -d @1 {} +
    find kernel -print0 | sort -z | cpio --null --reproducible -o -H newc > "$out"
  '';
in

{
  boot = {
    initrd.prepend = [ "${bc250AcpiOverride}" ];
    kernelParams = [
      "quiet"
      "amd_iommu=off"
      "mitigations=off"
      "amd_pstate=disable"
      "processor.ignore_ppc=1"
      "ttm.pages_limit=3959290"
      "usbcore.autosuspend=-1"
      "zswap.enabled=1"
      "zswap.shrinker_enabled=1"
    ];
    kernel.sysctl = {
      "vm.compaction_proactiveness" = 0;
      "vm.page-cluster" = 0;
      "vm.swappiness" = 100;
      "vm.watermark_boost_factor" = 0;
      "vm.watermark_scale_factor" = 125;
    };
  };

  powerManagement.cpuFreqGovernor = "performance";

  # zswap sends pages that do not compress to the NVMe; zram kept them in RAM.
  swapDevices = [{ device = "/swapfile"; size = 16 * 1024; }];

  systemd.tmpfiles.rules = [
    "w /sys/kernel/mm/transparent_hugepage/defrag - - - - defer"
  ];

  systemd.sleep.settings.Sleep = {
    AllowSuspend = "no";
    AllowHibernation = "no";
    AllowHybridSleep = "no";
    AllowSuspendThenHibernate = "no";
  };

  environment.etc."cyan-skillfish-governor-smu/config.toml".source =
    (pkgs.formats.toml { }).generate "cyan-skillfish-governor-smu.toml" {
      # Leave time for D-Bus after 65 × 1 ms samples.
      timing.intervals.sample = 1000;
      timing.intervals.adjust = 80000;
      timing.burst-samples = 64;
      timing.down-events = 10;
      timing.ramp-rates.normal = 0.625;
      timing.ramp-rates.burst = 1.25;
      frequency-thresholds.adjust = 25;
      load-target.upper = 0.85;
      load-target.lower = 0.70;
      temperature.throttling = 90;
      temperature.throttling_recovery = 85;
      gpu-usage.fix-freq = true;
      gpu-usage.temp-read = "sysfs";
      safe-points = [
        { frequency = 350; voltage = 700; }
        { frequency = 500; voltage = 700; }
        { frequency = 1000; voltage = 800; }
        { frequency = 1175; voltage = 850; }
        { frequency = 1500; voltage = 900; }
        { frequency = 1600; voltage = 910; }
        { frequency = 1700; voltage = 925; }
        { frequency = 1850; voltage = 940; }
        { frequency = 2000; voltage = 980; }
      ];
      dbus.enabled = true;
    };

  services.dbus.packages = [ pkgs.cyan-skillfish-governor-smu ];

  systemd.services.cyan-skillfish-governor-smu = {
    description = "Cyan Skillfish SMU GPU governor";
    path = [ pkgs.util-linux ];
    wantedBy = [ "multi-user.target" ];
    after = [ "dbus.service" ];
    requires = [ "dbus.service" ];
    restartTriggers = [ config.environment.etc."cyan-skillfish-governor-smu/config.toml".source ];
    serviceConfig = {
      ExecStart = "${pkgs.cyan-skillfish-governor-smu}/bin/cyan-skillfish-governor-smu /etc/cyan-skillfish-governor-smu/config.toml";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };
}
