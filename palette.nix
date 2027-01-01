# The dotfiles repeat these values by hand: Theme.qml, zen.rasi and MangoHud.
{ lib }:
let
  slots = {
    base00 = "000000";
    base01 = "121212";
    base02 = "222222";
    base03 = "333333";
    base04 = "999999";
    base05 = "c1c1c1";
    base06 = "999999";
    base07 = "c1c1c1";
    base08 = "5f8787";
    base09 = "aaaaaa";
    base0A = "e78a53";
    base0B = "fbcb97";
    base0C = "aaaaaa";
    base0D = "888888";
    base0E = "999999";
    base0F = "444444";
  };

  colors = slots // {
    bg = slots.base00;
    panel = slots.base01;
    surface = slots.base02;
    line = slots.base03;
    muted = slots.base03;
    dim = slots.base04;
    fg = slots.base05;
    accent = slots.base05;
    onAccent = slots.base00;
    alert = slots.base0A;
    warn = slots.base0B;
    ok = slots.base08;
  };

  toRgb = color: lib.concatMapStringsSep ";"
    (i: toString (lib.fromHexString (builtins.substring i 2 color)))
    [ 0 2 4 ];
in
colors // {
  name = "Black Metal (Bathory)";
  hex = lib.mapAttrs (_: color: "#${color}") colors;
  rgb = lib.mapAttrs (_: toRgb) colors;
}
