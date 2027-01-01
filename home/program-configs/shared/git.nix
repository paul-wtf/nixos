{ palette, ... }:
{
  programs.git = {
    enable = true;
    lfs.enable = true;
    ignores = [ ".codegraph/" ];

    signing = {
      # Pinned with "!" so gpg does not pick the other signing subkey on its own.
      # The secret subkey of A86663FE8C6B0713 is imported manually per machine.
      key = "1BDC71D099F85D10!";
      format = "openpgp";
      signByDefault = true;
    };

    settings = {
      user = {
        name = "Paul Reitmayer";
        email = "paul.reitmayer@pm.me";
      };
      pull.rebase = true;
      rerere.enabled = true;
      diff.algorithm = "histogram";
      merge.conflictStyle = "zdiff3";
    };
  };

  programs.delta = {
    enable = true;
    enableGitIntegration = true;
    options = with palette.hex; {
      syntax-theme = "base16";
      minus-style = "${base08} ${panel}";
      plus-style = "${base0B} ${panel}";
      minus-emph-style = "${base08} ${surface}";
      plus-emph-style = "${base0B} ${surface}";
      line-numbers-minus-style = base08;
      line-numbers-plus-style = base0B;
      file-style = "${fg} bold";
    };
  };
}
