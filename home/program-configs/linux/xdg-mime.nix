{ lib, pkgs, ... }:
let
  imageTypes = [ "png" "jpeg" "gif" "webp" "bmp" "tiff" "svg+xml" "avif" "heic" ];
in
{
  home.packages = [ pkgs.feh ];

  # Default applications for file types (writes ~/.config/mimeapps.list)
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "inode/directory" = "thunar.desktop";   # open folders with Thunar
      "inode/mount-point" = "thunar.desktop";
      "text/html" = "brave-origin.desktop";
      "x-scheme-handler/http" = "brave-origin.desktop";
      "x-scheme-handler/https" = "brave-origin.desktop";
      "x-scheme-handler/about" = "brave-origin.desktop";
      "x-scheme-handler/unknown" = "brave-origin.desktop";
      "x-scheme-handler/tidaLuna" = "tidal-hifi.desktop";
      "x-scheme-handler/claude-cli" = "claude-code-url-handler.desktop";
      "x-scheme-handler/tg" = "org.telegram.desktop.desktop";
      "x-scheme-handler/tonsite" = "org.telegram.desktop.desktop";
      "x-scheme-handler/magnet" = "org.qbittorrent.qBittorrent.desktop";
      "application/x-bittorrent" = "org.qbittorrent.qBittorrent.desktop";
    } // lib.genAttrs (map (t: "image/${t}") imageTypes) (_: "feh.desktop");
    associations.added = {
      "x-scheme-handler/tg" = "org.telegram.desktop.desktop";
      "x-scheme-handler/tonsite" = "org.telegram.desktop.desktop";
    };
  };
}
