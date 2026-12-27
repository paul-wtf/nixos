{
  writeShellApplication,
  coreutils,
  curl,
  findutils,
  gnugrep,
  inotify-tools,
  libnotify,
  psmisc,
}:
writeShellApplication {
  name = "clips-upload";
  runtimeInputs = [
    coreutils
    curl
    findutils
    gnugrep
    inotify-tools
    libnotify
    psmisc
  ];
  text = ''
    clips="$HOME/Videos/Clips"
    token_file="$HOME/.config/fireshare/upload-token"
    state="$STATE_DIRECTORY/uploaded"
    resp="$STATE_DIRECTORY/response"
    url=''${CLIPS_UPLOAD_URL:-https://clips.paul.wtf/api/upload/token}
    status_file="$RUNTIME_DIRECTORY/status.json"
    queued=0 failed=false failed_at=0 saved_at=0

    if [ ! -r "$token_file" ]; then
      echo "No Fireshare upload token at $token_file" >&2
      exit 1
    fi

    write_status() {
      local st=idle
      if [ "$queued" -gt 0 ]; then
        st=uploading
      fi
      {
        printf '{"state":"%s","queued":%d,"failed":%s,"failedAt":%d,"savedAt":%d}\n' \
          "$st" "$queued" "$failed" "$failed_at" "$saved_at" > "$status_file.tmp" &&
          mv -f -- "$status_file.tmp" "$status_file"
      } 2>/dev/null || true
    }

    upload_failed() {
      failed=true
      failed_at=$(date +%s)
      write_status
    }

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
      local base form_name
      base=$(basename -- "$file")
      # curl ends an unquoted filename at "," or ";".
      form_name=''${base//\\/\\\\}
      form_name=''${form_name//\"/\\\"}
      # Fireshare rewrites the whole clip on S3 before it answers, and curl counts that silence as a stall.
      for attempt in 1 2 3 4 5; do
        code=$(curl -sS --connect-timeout 15 --speed-limit 10240 --speed-time 600 \
          -K <(printf 'header = "Authorization: Bearer %s"\n' "$(< "$token_file")") \
          -o "$resp" -w '%{http_code}' \
          --form "file=@-;filename=\"$form_name\";type=video/mp4" "''${args[@]}" "$url" \
          < "$file") || code=000
        case $code in
          201 | 409)
            echo "$file" >> "$state"
            echo "Uploaded $file ($code)"
            failed=false
            return 0
            ;;
          400 | 401 | 403 | 413)
            upload_failed
            notify "Clip upload rejected ($code)" "$base: $(head -c 300 "$resp" 2>/dev/null)"
            return 1
            ;;
        esac
        echo "Upload of $file failed ($code), attempt $attempt" >&2
        sleep $((attempt * ''${CLIPS_UPLOAD_BACKOFF:-30}))
      done
      upload_failed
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
      local now mtime
      mtime=$(stat -c %Y -- "$file") || return 0
      now=$(date +%s)
      if [ $((now - mtime)) -lt 120 ]; then
        saved_at=$now
        write_status
      fi
      upload "$file" "$(basename -- "$file" .mp4)" "$folder"
    }

    scan() {
      local file pending=()
      while IFS= read -r file; do
        grep -qxF -- "$file" "$state" || pending+=("$file")
      done < <(find "$clips" -type f -name '*.mp4' | sort)
      queued=''${#pending[@]}
      write_status
      for file in "''${pending[@]}"; do
        handle "$file" || true
        queued=$((queued - 1))
        write_status
      done
    }

    write_status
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
}
