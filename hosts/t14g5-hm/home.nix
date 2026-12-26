{ config, pkgs, ... }:
let
  user = "ktaf";
  editor = "code --wait";
in
{
  imports = [
    ../../_modules/git.nix
    ./walter.nix
  ];

  nixpkgs.config.allowUnfree = true;

  programs.home-manager.enable = true;

  programs.git = {
    lfs.enable = true;
    settings = {
      core.editor = editor;
      push.autoSetupRemote = true;
    };
  };

  programs.google-chrome = {
    enable = true;
    commandLineArgs = [
      "--ozone-platform=wayland"
      "--use-angle=vulkan"
      "--enable-features=Vulkan,VulkanFromANGLE"
    ];
  };

  targets.genericLinux = {
    enable = true;
    gpu.enable = true;
  };

  # desktop.quickshell = {
  #   enable = true;
  #   lockCommand = [ "/usr/bin/swaylock" "-f" ];
  # };

  services = {
    systembus-notify.enable = true;
    blueman-applet.enable = true;
    polkit-gnome.enable = true;
  };

  home = {
    username = user;
    homeDirectory = "/home/${user}";
    stateVersion = "26.05";

    sessionPath = [ "${config.home.homeDirectory}/.local/bin" ];

    sessionVariables = {
      # Wayland configuration
      QT_QPA_PLATFORM = "wayland;xcb";
      QT_WAYLAND_DISABLE_WINDOWDECORATION = "1";
      SDL_VIDEODRIVER = "wayland,x11";
      # Used by the nixpkgs Chrome wrapper even outside NixOS.
      NIXOS_OZONE_WL = "1";
      ELECTRON_OZONE_PLATFORM_HINT = "auto";

      # Graphics
      GSK_RENDERER = "gl";
      XCURSOR_THEME = "Adwaita";

      # Default applications
      SHELL = "$HOME/.nix-profile/bin/zsh";
      TERMINAL = "alacritty";
      VISUAL = editor;
      EDITOR = editor;
      BROWSER = "google-chrome-stable";
      PAGER = "less";

      # Miscellaneous
      DOCKER_CONFIG = "$HOME/.config/docker";
      LESSHISTFILE = "-";
      _JAVA_AWT_WM_NONREPARENTING = "1";

      # Work
      KUBE_EDITOR = editor;
      TENV_DETACHED_PROXY = "false";
      TG_LOG_FORMAT = "bare";
      TG_LOG_LEVEL = "warn";
      TG_PARALLELISM = "4";
      SSH_AUTH_SOCK = "$(gpgconf --list-dirs agent-ssh-socket)";

      # Local AI
      OLLAMA_IGPU_ENABLE = "1";
    };

    packages = with pkgs; [
      # Desktop and communication
      bitwarden-desktop
      blueman
      ffmpeg
      # mission-center
      obsidian
      pulseaudio
      slack
      telegram-desktop

      # Terminal and hardware
      bat
      eza
      fastfetch
      fzf
      htop
      libinput
      mesa-demos
      ripgrep
      usbview
      v4l-utils
      yq
      # libdigidocpp
      # qdigidoc

      # Development
      gcc
      gh
      gnumake
      go
      nodejs_26
      pinact
      pre-commit
      rizin
      uv
      vscode
      yamllint

      # AI assistants and local inference
      antigravity-cli
      antigravity-ide
      # claude-agent-acp
      # claude-code
      codex
      codex-acp
      comfyui
      goose-cli
      herdr
      ollama-vulkan
      pi-coding-agent
      rtk
      unsloth-desktop

      # Azure and Kubernetes
      (azure-cli.withExtensions (with azure-cli-extensions; [
        azure-devops
        containerapp
        costmanagement
        fzf
        resource-graph
        quota
        terraform
        dataprotection
      ]))
      k9s
      kind
      krew
      kubectl
      kubectx
      kubelogin
      kubernetes-helm
      kubeseal

      # Infrastructure and observability
      inframap
      mcp-grafana
      tenv
      terraform-docs
      terraform-mcp-server
      tfautomv
      tflint
      vault
      vsh

      # Networking and remote access
      nmap
      remmina
      sshfs
      subnetcalc
      virt-manager
      wayvnc
      whois
      winbox
    ];
  };

  xdg = {
    enable = true;
    configFile = {
      "environment.d/envvars.conf".text = ''
        PATH="$HOME/.nix-profile/bin:$PATH"
      '';

      "systemd/user/snap.prompting-client.daemon.service.d/90-require-apparmor.conf".text = ''
        [Unit]
        ConditionPathExists=/sys/kernel/security/apparmor/features
      '';

      # Read by the apt gamemode daemon. renice needs the user in the gamemode group.
      "gamemode.ini".text = ''
        [general]
        renice=10
      '';

      "swaylock/config".text = ''
        image=${config.home.homeDirectory}/mario.gif
      '';
    };
  };
}
