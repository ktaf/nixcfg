{ pkgs, ... }:

{
  powerManagement = {
    enable = true;
    cpuFreqGovernor = "powersave";
  };

  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="cpu", ATTR{cpufreq/energy_performance_preference}="balance_power"
    # Sustained package power limit: 65 W -> 35 W. Short turbo bursts keep the stock limit.
    ACTION=="add|change", SUBSYSTEM=="powercap", KERNEL=="intel-rapl:0", ATTR{constraint_0_name}=="long_term", ATTR{constraint_0_power_limit_uw}="35000000"
  '';

  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
    priority = 100;
  };

  boot.kernel.sysctl = {
    "vm.swappiness" = 100;
    "vm.page-cluster" = 0;
  };

  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [ intel-media-driver intel-compute-runtime-legacy1 ];
  };

  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [ "/" "/data" "/media" ];
  };

  services.smartd = {
    enable = true;
    autodetect = true;
  };
}
