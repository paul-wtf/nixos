{ pkgs, ... }:
let
  upload = pkgs.callPackage ./clips-upload-script.nix { };
in
{
  systemd.user.services.clips-upload = {
    Unit = {
      Description = "Upload new gpu-screen-recorder clips to Fireshare";
      ConditionPathExists = "%h/.config/fireshare/upload-token";
    };
    Service = {
      ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p %h/Videos/Clips";
      ExecStart = "${upload}/bin/clips-upload";
      StateDirectory = "clips-upload";
      RuntimeDirectory = "clips-upload";
      Restart = "on-failure";
      RestartSec = "1min";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
