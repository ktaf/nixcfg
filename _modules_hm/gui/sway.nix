{ pkgs, config, lib, ... }:
let
  inherit (config.wayland.windowManager.sway.config) modifier menu;
  # Use Ubuntu's PAM configuration for screen locking.
  lock = "/usr/bin/swaylock -f";
  screenshotDir = "$HOME/Pictures/Screenshots/$(date +%Y-%m-%d)";
  screenshot = "${screenshotDir}/$(date +'%H-%M-%S').png";

  rule = criteria: command: { inherit criteria command; };
  sticky = "floating enable, sticky toggle";
  dialog = "floating enable, resize set width 680 height 400, move position center";
  game = "max_render_time off, allow_tearing yes";
in
{
  systemd.user.services.awww = {
    Unit = {
      Description = "Wallpaper daemon for Wayland";
      After = [ "sway-session.target" ];
      PartOf = [ "sway-session.target" ];
    };
    Service = {
      Environment = "AWWW_TRANSITION_FPS=30";
      ExecStart = "${pkgs.awww}/bin/awww-daemon";
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = [ "sway-session.target" ];
  };

  wayland.windowManager.sway = {
    enable = true;
    xwayland = true;
    checkConfig = false; # Vulkan cannot initialize inside the Nix build sandbox.

    extraSessionCommands = lib.mkDefault ''
      export WLR_RENDERER=vulkan
    '';

    systemd = {
      enable = true;
      variables = [ "--all" ];
    };

    config = {
      startup = [
        # Ubuntu needs the Nix portal directory for screen sharing at login.
        {
          command = "dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP=sway XDG_SESSION_DESKTOP=sway XDG_SESSION_TYPE=wayland XDG_DESKTOP_PORTAL_DIR=${config.home.profileDirectory}/share/xdg-desktop-portal/portals"
            + " && systemctl --user restart xdg-desktop-portal xdg-desktop-portal-wlr";
        }
        { command = "${pkgs.networkmanagerapplet}/bin/nm-applet --indicator"; }
        { command = "${pkgs.autotiling}/bin/autotiling"; }

        # Clipboard history
        {
          command = "${pkgs.wl-clipboard}/bin/wl-paste --type text --watch ${pkgs.cliphist}/bin/cliphist store";
        }
        {
          command = "${pkgs.wl-clipboard}/bin/wl-paste --type image --watch ${pkgs.cliphist}/bin/cliphist store";
        }

        # Applications
        { command = "google-chrome-stable --profile-directory=Default --disable-features=RegistrationDeprecation"; }
        { command = "slack"; }

        # Screen locking
        {
          command = ''
            ${pkgs.swayidle}/bin/swayidle -w \
              timeout 300 '${lock}' \
              timeout 600 'swaymsg "output * dpms off"' \
              resume 'swaymsg "output * dpms on"' \
              before-sleep '${pkgs.playerctl}/bin/playerctl pause' \
              before-sleep '${lock}'
          '';
        }
      ];

      modifier = "Mod4";
      terminal = "${pkgs.alacritty}/bin/alacritty";
      menu = "${pkgs.rofi}/bin/rofi -show";

      gaps = {
        inner = 2;
        outer = 2;
        smartGaps = true;
        smartBorders = "on";
      };

      focus.followMouse = "always";
      defaultWorkspace = "workspace number 1";

      assigns = {
        "2" = [{ class = "^Kourosh$"; }];
        "3" = [{ class = "^Slack$"; } { class = "^Work$"; }];
        "4" = [{ app_id = "^org.telegram.desktop$"; }];
      };

      input = {
        "*" = {
          xkb_layout = "us,ir";
          xkb_options = "grp:alt_shift_toggle";
          xkb_numlock = "enable";
        };
      };

      # Home Manager supplies the workspace, movement and layout bindings.
      keybindings = lib.mkOptionDefault {
        "${modifier}+q" = "kill";
        "${modifier}+r" = "exec ${menu}";
        "${modifier}+l" = "exec ${lock}";
        "${modifier}+f" = "fullscreen";
        "${modifier}+N" = "exec swaync-client -t -sw";
        "${modifier}+Shift+V" = "exec cliphist list | rofi -dmenu | cliphist decode | wl-copy";

        # Screenshots
        "Print" = "exec mkdir -p ${screenshotDir} && grim ${screenshot}";
        "Shift+Print" = ''exec area=$(slurp) && mkdir -p ${screenshotDir} && grim -g "$area" ${screenshot}'';
        "${modifier}+Print" = ''exec area=$(slurp) && grim -g "$area" - | wl-copy'';

        # Media keys
        "XF86AudioRaiseVolume" = "exec ${pkgs.pulseaudio}/bin/pactl set-sink-volume @DEFAULT_SINK@ +5%";
        "XF86AudioLowerVolume" = "exec ${pkgs.pulseaudio}/bin/pactl set-sink-volume @DEFAULT_SINK@ -5%";
        "XF86AudioMute" = "exec ${pkgs.pulseaudio}/bin/pactl set-sink-mute @DEFAULT_SINK@ toggle";
        "XF86AudioMicMute" = "exec ${pkgs.pulseaudio}/bin/pactl set-source-mute @DEFAULT_SOURCE@ toggle";
        "XF86MonBrightnessDown" = "exec ${pkgs.brightnessctl}/bin/brightnessctl set 5%-";
        "XF86MonBrightnessUp" = "exec ${pkgs.brightnessctl}/bin/brightnessctl set 5%+";
        "XF86AudioPlay" = "exec ${pkgs.playerctl}/bin/playerctl play-pause";
        "XF86AudioNext" = "exec ${pkgs.playerctl}/bin/playerctl next";
        "XF86AudioPrev" = "exec ${pkgs.playerctl}/bin/playerctl previous";
        "XF86Search" = "exec ${menu}";
      };

      window = {
        titlebar = false;
        border = 2;
        commands = [
          (rule { class = "^.*"; } "max_render_time 1")
          (rule { app_id = "^.*"; } "max_render_time 1")

          (rule { title = "TelegramDesktop"; } sticky)
          (rule { title = "Picture in picture"; } sticky)
          (rule { title = "Meet"; } sticky)
          (rule { app_id = "blueman-manager"; } dialog)
          (rule { app_id = "pavucontrol"; } dialog)
          (rule { app_id = "nm-connection-editor"; } "floating enable, move position center")
          (rule { title = "Calculator"; } "floating enable, move center")
          (rule { app_id = "org.telegram.desktop"; } "resize set width 1020 height 260, move right")
          (rule { class = "Slack"; } "move position right, resize set width 735 height 1036")
          (rule { title = "File Operation Progress"; } sticky)
          (rule { title = "Confirm to replace files"; } sticky)
          (rule { title = "^Sign in"; window_type = "dialog"; } sticky)
          (rule { title = "^Logige sisse"; } sticky)

          (rule { class = "^.*"; } "inhibit_idle fullscreen")
          (rule { app_id = "^.*"; } "inhibit_idle fullscreen")
          (rule { class = "^steam_app_"; } game)
          (rule { app_id = "^gamescope$"; } game)
        ];
      };

      bars = [{
        command = "waybar";
        trayOutput = "*";
      }];
    };

    extraConfig = ''
      bindswitch --reload --locked lid:on output eDP-1 disable
      bindswitch --reload --locked lid:off output eDP-1 enable
      output * allow_tearing yes
    '';
  };

  home.file.".local/bin/wallpaper-switch" = {
    executable = true;
    text = ''
      #!/bin/sh
      set -eu
      CURSOR_POS=$(swaymsg -t get_outputs | jq -r '.[] | select(.focused) | .rect | "\(.x + .width / 2),\(.y + .height / 2)"')

      exec ${pkgs.awww}/bin/awww img "$1" \
        --transition-type random \
        --transition-fps 60 \
        --transition-duration 2 \
        --transition-pos "$CURSOR_POS"
    '';
  };

  home.file.".local/bin/wallpaper-random" = {
    executable = true;
    text = ''
      #!/bin/sh
      set -eu
      wallpaper=$(find "$HOME/nixcfg/extras/wallpapers" -type f \
        \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.gif' \) | shuf -n 1)
      [ -n "$wallpaper" ] || exit 1
      exec "$HOME/.local/bin/wallpaper-switch" "$wallpaper"
    '';
  };
}
