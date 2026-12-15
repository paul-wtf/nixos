{ ... }:
{
  programs.gpg.enable = true;

  services.gpg-agent = {
    enable = true;
    enableSshSupport = true;
    # Authentication subkey 0DB880C493B477BD of A86663FE8C6B0713, by keygrip.
    sshKeys = [ "53D5539748A47533E578E461762E97FA1D3D8F6A" ];
    # One unlock carries a working day for unattended git/SSH calls.
    defaultCacheTtl = 28800;
    maxCacheTtl = 86400;
    defaultCacheTtlSsh = 28800;
    maxCacheTtlSsh = 86400;
  };
}
