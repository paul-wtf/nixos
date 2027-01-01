{ ... }:
{
  # Accounts are set up by hand in the app; Nix only provides the client.
  programs.thunderbird = {
    enable = true;
    profiles.default = {
      isDefault = true;
      settings = {
        "extensions.activeThemeID" = "thunderbird-compact-dark@mozilla.org";
      };
    };
  };
}
