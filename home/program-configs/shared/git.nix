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
      dark = true;
      syntax-theme = "base16";
      blame-palette = "${bg} ${panel} ${surface} ${line}";

      commit-decoration-style = "${dim} bold box ul";
      file-style = "${fg} bold";
      file-decoration-style = dim;
      hunk-header-style = "file line-number syntax";
      hunk-header-decoration-style = "${dim} box ul";
      hunk-header-file-style = "bold";
      hunk-header-line-number-style = "bold ${dim}";

      minus-style = "${base08} ${panel}";
      plus-style = "${base0B} ${panel}";
      minus-emph-style = "bold ${base08} ${surface}";
      plus-emph-style = "bold ${base0B} ${surface}";

      line-numbers-left-style = dim;
      line-numbers-right-style = dim;
      line-numbers-zero-style = dim;
      line-numbers-minus-style = "bold ${base08}";
      line-numbers-plus-style = "bold ${base0B}";
    };
  };
}
