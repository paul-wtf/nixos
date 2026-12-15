{ pkgs, streamcontroller-tidal, ... }:
let
  # Upstream mismatch in the nixpkgs 1.5.0-beta.14 packaging (2026-08-07):
  # streamcontroller-streamdeck 0.1.7 dropped the legacy DeviceManager.USB_*
  # aliases; those IDs now only live in StreamDeck.ProductIDs. StreamController
  # still reads them off DeviceManager, so every deck reset dies with
  # "type object 'DeviceManager' has no attribute 'USB_VID_ELGATO'".
  # Drop the patch once nixpkgs ships a StreamController that matches
  # streamdeck 0.1.7.
  #
  # websockets is not part of the upstream package (only websocket-client), but
  # the Tidal plugin imports it. The plugin backend runs directly inside the
  # StreamController Python process and `pip install` does not work on NixOS, so
  # the library is injected into the package here.
  streamcontroller = pkgs.streamcontroller.overrideAttrs (old: {
    buildInputs = old.buildInputs ++ [ pkgs.python3Packages.websockets ];

    postPatch = (old.postPatch or "") + ''
      for f in main.py src/backend/DeckManagement/DeckManager.py; do
        substituteInPlace "$f" \
          --replace-fail "from StreamDeck.DeviceManager import DeviceManager" \
            $'from StreamDeck.DeviceManager import DeviceManager\nfrom StreamDeck.ProductIDs import USBVendorIDs, USBProductIDs' \
          --replace-fail "DeviceManager.USB_VID_" "USBVendorIDs.USB_VID_" \
          --replace-fail "DeviceManager.USB_PID_" "USBProductIDs.USB_PID_"
      done
    '';
  });
in
{
  # StreamController (Stream Deck control).
  environment.systemPackages = [ streamcontroller ];

  # The udev rule from the package enables access to the Stream Deck USB HID
  # without root (otherwise StreamController does not find the device).
  services.udev.packages = [ streamcontroller ];

  # Link the Tidal plugin declaratively into the StreamController plugin folder.
  # StreamController natively (no Flatpak) uses the data path
  # ~/.var/app/com.core447.StreamController/data, plugins live underneath it.
  # The folder name must match the plugin-id from manifest.json.
  home-manager.users.paul.home.file.".var/app/com.core447.StreamController/data/plugins/wtf_paul_TidalController".source =
    streamcontroller-tidal;

  home-manager.users.paul.systemd.user.services.streamcontroller = {
    Unit = {
      Description = "StreamController";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${streamcontroller}/bin/streamcontroller -b";
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
