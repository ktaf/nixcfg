{ config, pkgs, user, ... }: {
  imports = [
    ./hardware-configuration.nix
    ./network.nix
    ./gpu-unlock.nix
    ./ai.nix
    ./comfyui.nix
    ./open-webui.nix
    ../../_modules/shell.nix
    ../../_modules/git.nix
  ];

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;
    max-jobs = 1;
    cores = 10;
    # Ready CUDA builds. Do not set cudaCapabilities, because the cache then has no match.
    substituters = [ "https://cache.nixos-cuda.org" ];
    trusted-public-keys = [ "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M=" ];
  };
  nixpkgs.config.allowUnfree = true;

  boot = {
    kernelPackages = pkgs.linuxPackages_7_3;
    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 3; # 512 MiB EFI partition
      };
      efi.canTouchEfiVariables = true;
    };
  };

  zramSwap = {
    enable = true;
    memoryPercent = 25;
  };

  services = {
    fwupd.enable = true;
    thermald.enable = true;
    btrfs.autoScrub.enable = true;
    smartd.enable = true;
  };

  time.timeZone = "Europe/Tallinn";
  i18n.defaultLocale = "en_GB.UTF-8";

  environment.systemPackages = with pkgs; [
    # Core utilities
    bat
    eza
    git-lfs
    htop
    vim
    wget
    unzip
    openssl

    # System monitoring and hardware tools
    pciutils
    ethtool
    smartmontools
    lm_sensors
    lshw
    fastfetch
    config.boot.kernelPackages.turbostat
    powertop
    nvme-cli
    intel-gpu-tools
    libva-utils
    iperf
    compsize

    # AI tools
    docker-compose
    huggingface-cli
  ];

  users.users.${user} = {
    isNormalUser = true;
    description = "Kourosh";
    extraGroups = [ "wheel" "networkmanager" "comfyui" "docker" ];
  };

  system.stateVersion = "26.05";
}
