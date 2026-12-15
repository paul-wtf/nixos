{ ... }:
{
  # Solaar over Piper: libratbag has no device entry for the PRO X Superlight 2
  # (046d:40a9), while Solaar probes HID++ 2.0 features at runtime.
  programs.solaar = {
    enable = true;
    # Settings outside an onboard profile are reapplied by Solaar on reconnect.
    userService = {
      enable = true;
      window = "hide";
      extraArgs = [ "--restart-on-wake-up" ];
    };
  };

  # Upstream sets after = [ "dbus.service" ]; wait for the Wayland session so
  # the tray icon registers reliably under Hyprland/UWSM.
  systemd.user.services.solaar.after = [ "graphical-session.target" ];
}
