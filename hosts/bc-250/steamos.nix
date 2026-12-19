{ config, pkgs, user, ... }: {

  # Minimal fonts for Steam+Proton
  fonts.packages = with pkgs; [
    corefonts
    vista-fonts
    liberation_ttf
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
  ];

  environment = {
    systemPackages = with pkgs; [
      # Gaming diagnostics
      mesa-bc250 # The stock mesa here adds a second RADV driver, and games select it.
      mesa-demos
      vulkan-loader
      vulkan-tools
      libGL
      libGLU
      nvtop
      mangohud
      keyutils
      pulseaudio
    ];

    sessionVariables = {
      # Force RADV driver (not AMDVLK)
      AMD_VULKAN_ICD = "RADV";

      # On-disk cache under ~/.cache; default is 1G, which re-stutters on replay.
      MESA_SHADER_CACHE_MAX_SIZE = "32G";

      # # Use Zink (OpenGL over Vulkan) for better performance
      # MESA_LOADER_DRIVER_OVERRIDE = "zink";
    };
  };

  # Controllers / input
  hardware.uinput.enable = true;
  services.udev.packages = with pkgs; [ game-devices-udev-rules ];

  # Audio (Steam/Proton friendly)
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };

  # Steam + Gamescope: boot straight into Steam Big Picture without a DM
  programs = {
    steam = {
      enable = true;
      package = pkgs.steam.override {
        extraEnv.RADV_PERFTEST = "nircache";
      };
      protontricks.enable = true;
      extraCompatPackages = with pkgs; [ proton-ge-bin ];
    };
    gamescope = {
      enable = true;
      capSysNice = true;
    };
    gamemode.enable = true;
  };

  # No display manager: autologin on tty1
  services.getty.autologinUser = user;

  # Steam creates app-steam-app<ID>-<PID>.scope for each game.
  systemd.user.services.bc250-game-clock = {
    description = "Request a 1000 MHz GPU minimum for Steam games";
    wantedBy = [ "app-steam-.scope" ];
    unitConfig.StopWhenUnneeded = true;
    path = [ pkgs.bash ];
    serviceConfig = let
      setRange = "${pkgs.cyan-skillfish-governor-smu}/bin/cyan-skillfish-performance-mode --range";
    in {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${setRange} 1000 0";
      ExecStopPost = "${setRange} 0 0";
    };
  };

  systemd.user.services.steam-gamescope = {
    description = "Steam in Gamescope (TTY1)";
    wantedBy = [ "default.target" ];
    path = [ "/run/wrappers" "/run/current-system/sw" pkgs.mangohud pkgs.gamescope ];
    environment.MANGOHUD_CONFIG = "preset=2,cpu_mhz,gpu_core_clock,cpu_temp,gpu_temp";
    serviceConfig = {
      Type = "simple";
      Restart = "on-failure";
      RestartSec = "2s";
      StandardOutput = "journal";
      StandardError = "journal";
      # The /run/wrappers capability wrapper passes cap_sys_nice via AMBIENT caps,
      # setpriv strips the ambient/inheritable sets for the Steam side only; gamescope keeps its RT cap.
      ExecStart = "/run/wrappers/bin/gamescope -e -f --mangoapp -- ${pkgs.util-linux}/bin/setpriv --ambient-caps -all --inh-caps -all ${config.programs.steam.package}/bin/steam -gamepadui";
    };
  };

  hardware = {
    xone.enable = true; # XBOX Drivers
    graphics.package = pkgs.mesa-bc250;
  };

  nixpkgs.overlays = [ (import ./mesa-bc250.nix) ];
}
