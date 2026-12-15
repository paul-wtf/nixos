{ pkgs, ... }:
let
  upload = pkgs.writeShellApplication {
    name = "clips-upload";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.curl
      pkgs.findutils
      pkgs.gnugrep
      pkgs.inotify-tools
      pkgs.libnotify
      pkgs.psmisc
    ];
    text = ''
      clips="$HOME/Videos/Clips"
      token_file="$HOME/.config/fireshare/upload-token"
      state="$STATE_DIRECTORY/uploaded"
      resp="$STATE_DIRECTORY/response"
      url=https://clips.paul.wtf/api/upload/token

      if [ ! -r "$token_file" ]; then
        echo "No Fireshare upload token at $token_file" >&2
        exit 1
      fi

      notify() {
        echo "$1: $2" >&2
        notify-send -a clips-upload "$1" "$2" || true
      }

      # Clips that predate this service were already rsynced and stay as they are.
      if [ ! -e "$state" ]; then
        find "$clips" -type f -name '*.mp4' > "$state"
      fi

      # gpu-screen-recorder may close and reopen a clip while muxing it.
      settle() {
        local prev=-1 size
        while [ -f "$1" ]; do
          size=$(stat -c %s -- "$1")
          if [ "$size" = "$prev" ] && ! fuser -s -- "$1" 2>/dev/null; then
            return 0
          fi
          prev=$size
          sleep 2
        done
        return 1
      }

      upload() {
        local file=$1 title=$2 folder=$3 code attempt
        local args=(--form-string "title=$title")
        if [ -n "$folder" ]; then
          args+=(--form-string "folder=$folder")
        fi
        local base
        base=$(basename -- "$file")
        for attempt in 1 2 3 4 5; do
          code=$(curl -sS --connect-timeout 15 --speed-limit 10240 --speed-time 60 \
            -K <(printf 'header = "Authorization: Bearer %s"\n' "$(< "$token_file")") \
            -o "$resp" -w '%{http_code}' \
            --form "file=@-;filename=$base;type=video/mp4" "''${args[@]}" "$url" \
            < "$file") || code=000
          case $code in
            201 | 409)
              echo "$file" >> "$state"
              echo "Uploaded $file ($code)"
              return 0
              ;;
            400 | 401 | 403 | 413)
              notify "Clip upload rejected ($code)" "$base: $(head -c 300 "$resp" 2>/dev/null)"
              return 1
              ;;
          esac
          echo "Upload of $file failed ($code), attempt $attempt" >&2
          sleep $((attempt * 30))
        done
        notify "Clip upload failed" "$base stays queued for the next scan"
        return 1
      }

      handle() {
        local file=$1 rel dir folder=""
        rel=''${file#"$clips"/}
        dir=$(dirname -- "$rel")
        if [ "$dir" != . ]; then
          folder=$dir
        fi
        settle "$file" || return 0
        upload "$file" "$(basename -- "$file" .mp4)" "$folder"
      }

      scan() {
        local file
        find "$clips" -type f -name '*.mp4' | sort | while IFS= read -r file; do
          grep -qxF -- "$file" "$state" || handle "$file" || true
        done
      }

      scan
      exec 3< <(inotifywait -m -r -q -e create -e close_write -e moved_to --format '%e %w%f' "$clips")
      while true; do
        if IFS=' ' read -r -t 1800 events file <&3; then
          case "$events|$file" in
            *ISDIR*) sleep 2; scan ;;
            *.mp4) scan ;;
          esac
        else
          # Periodic fallback scan for clips that previously failed all retries.
          scan
        fi
      done
    '';
  };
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
      Restart = "on-failure";
      RestartSec = "1min";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
