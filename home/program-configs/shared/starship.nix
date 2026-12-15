{ ... }:
let
  # Nerd Font glyphs as JSON escapes so private-use codepoints survive editor roundtrips.
  sep        = builtins.fromJSON ''"\ue0b0"'';
  iconLock   = builtins.fromJSON ''"\uf023"'';
  iconHome   = builtins.fromJSON ''"\uf015"'';
  iconBranch = builtins.fromJSON ''"\ue0a0"'';
  iconTimer  = builtins.fromJSON ''"\uf252"'';
  iconClock  = builtins.fromJSON ''"\udb80\udcf0"'';
  iconC      = builtins.fromJSON ''"\ue61e"'';
  iconCpp    = builtins.fromJSON ''"\ue61d"'';
  iconGo     = builtins.fromJSON ''"\ue627"'';
  iconJava   = builtins.fromJSON ''"\ue738"'';
  iconLua    = builtins.fromJSON ''"\ue620"'';
  iconNode   = builtins.fromJSON ''"\ue718"'';
  iconPython = builtins.fromJSON ''"\ue73c"'';
  iconRust   = builtins.fromJSON ''"\ue7a8"'';
  iconDocker = builtins.fromJSON ''"\uf308"'';
  iconNix    = builtins.fromJSON ''"\uf313"'';

  lang = symbol: {
    style = "fg:base bg:mauve";
    format = "[ $symbol($version) ]($style)";
    inherit symbol;
  };
in
{
  programs.starship = {
    enable = true;
    settings = {
      add_newline = false;

      format =
        "$directory" +
        "[${sep}](fg:teal bg:green)" +
        "$git_branch$git_status" +
        "[${sep}](fg:green bg:mauve)" +
        "$c$cpp$golang$java$lua$nodejs$python$rust$docker_context$nix_shell" +
        "[${sep}](fg:mauve bg:peach)" +
        "$cmd_duration" +
        "[${sep}](fg:peach bg:surface1)" +
        "$time" +
        "[${sep}](fg:surface1)" +
        "$character";

      character = {
        success_symbol = "[ ❯](mauve)";
        error_symbol = "[ ❯](red)";
        vimcmd_symbol = "[ ❮](green)";
      };

      directory = {
        style = "fg:base bg:teal";
        format = "[ $path ]($style)";
        truncation_length = 3;
        truncation_symbol = "…/";
        read_only = " ${iconLock}";
        home_symbol = "${iconHome} ~";
      };

      git_branch = {
        style = "fg:base bg:green";
        format = "[ $symbol$branch ]($style)";
        symbol = "${iconBranch} ";
      };

      git_status = {
        style = "fg:base bg:green";
        format = "[$all_status$ahead_behind ]($style)";
        conflicted = "⚠ ";
        ahead = "⇡\${count} ";
        behind = "⇣\${count} ";
        diverged = "⇕⇡\${ahead_count}⇣\${behind_count} ";
        up_to_date = "";
        untracked = "? ";
        stashed = "≡ ";
        modified = "● ";
        staged = "+ ";
        renamed = "» ";
        deleted = "✘ ";
      };

      cmd_duration = {
        min_time = 2000;
        style = "fg:base bg:peach";
        format = "[ ${iconTimer} $duration ]($style)";
      };

      time = {
        disabled = false;
        time_format = "%H:%M";
        style = "fg:text bg:surface1";
        format = "[ ${iconClock} $time ]($style)";
      };

      c      = lang "${iconC} ";
      cpp    = lang "${iconCpp} ";
      golang = lang "${iconGo} ";
      java   = lang "${iconJava} ";
      lua    = lang "${iconLua} ";
      nodejs = lang "${iconNode} ";
      python = lang "${iconPython} ";
      rust   = lang "${iconRust} ";

      docker_context = {
        style = "fg:base bg:mauve";
        format = "[ $symbol$context ]($style)";
        symbol = "${iconDocker} ";
      };

      nix_shell = {
        style = "fg:base bg:mauve";
        format = "[ $symbol$state( \\($name\\)) ]($style)";
        symbol = "${iconNix} ";
      };
    };
  };
}
