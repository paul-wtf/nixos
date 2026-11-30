{ lib, pkgs, llm-agents, ... }:
let
  agy = llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-cli;

  geminiReview = pkgs.writeShellApplication {
    name = "gemini-review";
    runtimeInputs = with pkgs; [ git python3 ];
    text = ''
      export AGY_BIN="''${AGY_BIN:-${lib.getExe agy}}"
      exec python3 ${./gemini-review.py} "$@"
    '';
  };
in
{
  programs.antigravity-cli = {
    enable = true;
    package = agy;
    # agy saves its own choices and permission grants in settings.json.
    mutableSettings = true;
  };

  home.packages = [ geminiReview ];

  programs.claude-code.skills.gemini-review = ./gemini-review-skill.md;

  programs.neovim.initLua = lib.mkAfter ''
    vim.keymap.set("n", "<leader>G", function()
      Snacks.terminal.toggle("agy", { win = { position = "right", width = 0.4 } })
    end, { desc = "Toggle Antigravity (Gemini)" })
  '';
}
