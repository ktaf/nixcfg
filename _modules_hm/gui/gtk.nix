{ config, pkgs, ... }:

let
  settings = {
    gtk-application-prefer-dark-theme = true;
    gtk-icon-theme-name = config.gtk.iconTheme.name;
  };
in
{
  gtk = {
    enable = true;
    theme = {
      name = "Adwaita-dark"; # Case-Sensitive
      package = pkgs.gnome-themes-extra;
    };
    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.papirus-icon-theme;
    };
    font = {
      name = "Hack Nerd Font 12";
      package = pkgs.hack-font;
    };
    gtk3.extraConfig = settings;
    gtk4.extraConfig = settings;
  };

  home.sessionVariables = {
    GTK_THEME = config.gtk.theme.name;
    ICON_THEME = config.gtk.iconTheme.name;
  };

  qt = {
    enable = true;
    style.name = "Adwaita-dark";
    platformTheme.name = "qtct";
  };
}
