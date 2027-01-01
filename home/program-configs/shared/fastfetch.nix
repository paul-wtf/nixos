{ palette, ... }:
let
  sys = "38;2;${palette.rgb.base0B}";
  hw = "38;2;${palette.rgb.base0A}";
  dim = "38;2;${palette.rgb.dim}";
  m = type: key: keyColor: { inherit type key keyColor; };
in
{
  # hyfetch (backend = "fastfetch") only provides the logo; selection and colors
  # of the info lines come from this config (~/.config/fastfetch/config.jsonc).
  # enable installs the binary on both platforms.
  programs.fastfetch = {
    enable = true;
    settings = {
      display = {
        separator = " ";
        key.width = 10;
      };
      modules = [
        {
          type = "title";
          color = {
            user = sys;
            at = dim;
            host = hw;
          };
        }
        {
          type = "custom";
          format = "─────────────────────";
          outputColor = dim;
        }
        (m "os" "OS" sys)
        # Only the board/device name, without the firmware version string after it
        ((m "host" "Host" sys) // { format = "{name}"; })
        (m "kernel" "Kernel" sys)
        (m "uptime" "Uptime" sys)
        (m "packages" "Packages" sys)
        (m "shell" "Shell" sys)
        (m "terminal" "Terminal" sys)
        (m "wm" "WM" sys)
        (m "cpu" "CPU" hw)
        (m "gpu" "GPU" hw)
        (m "memory" "RAM" hw)
        (m "disk" "Disk" hw)
        (m "display" "Display" hw)
        { type = "break"; }
        {
          type = "colors";
          symbol = "circle";
        }
      ];
    };
  };
}
