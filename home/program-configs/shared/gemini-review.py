import argparse
import json
import os
import shutil
import subprocess
import sys
import threading
import time

PROMPT = """You are a second reviewer of a code change. The unified diff against {base} is on stdin.
You may read any file in this repository to understand the context, but you must not change anything.

Report real problems only: bugs, security issues, data loss, broken behaviour, inputs the change
does not handle, and places where the change contradicts the repository's own conventions.
Skip style nitpicks.

For each finding give the severity (critical, important or minor), file:line, what is wrong, why it
matters and a concrete fix. Rank the findings by severity. If nothing is worth reporting, say so in
one line.
{focus}"""


def git(*args):
    return subprocess.run(["git", *args], check=True, capture_output=True, text=True).stdout


def default_base():
    for ref in ("origin/main", "origin/master", "main", "master"):
        if subprocess.run(["git", "rev-parse", "--verify", "-q", ref], capture_output=True).returncode == 0:
            return ref
    sys.exit("gemini-review: no base branch found, pass --base")


def nvim_log(*args):
    if os.environ.get("NVIM") and shutil.which("nvim-log"):
        subprocess.run(["nvim-log", *args], check=False)


def summarize(params):
    if not isinstance(params, dict):
        return ""
    for key in ("file_path", "absolute_path", "path", "dir_path", "pattern", "command", "query", "url"):
        if params.get(key):
            return str(params[key])[:160]
    return json.dumps(params)[:160]


def main():
    ap = argparse.ArgumentParser(prog="gemini-review", description="Second review of the current change by Gemini, read-only.")
    ap.add_argument("--base", help="branch or commit to diff against (default: origin/main or origin/master)")
    ap.add_argument("--focus", default="", help="what Gemini should pay particular attention to")
    ap.add_argument("--model", help="Gemini model")
    a = ap.parse_args()

    base = a.base or default_base()
    diff = git("diff", git("merge-base", base, "HEAD").strip())
    if not diff.strip():
        sys.exit(f"gemini-review: no changes against {base}")

    state = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
    os.makedirs(os.path.join(state, "nvim-log"), exist_ok=True)
    log_path = os.path.join(state, "nvim-log", time.strftime("%Y%m%d-%H%M%S") + "-gemini-review.log")
    open(log_path, "w").close()
    nvim_log("show", log_path, f"gemini review against {base}")

    prompt = PROMPT.format(base=base, focus=f"\nFocus: {a.focus}" if a.focus else "")
    cmd = [os.environ["GEMINI_BIN"], "--approval-mode", "plan", "--skip-trust", "-o", "stream-json", "-p", prompt]
    if a.model:
        cmd += ["-m", a.model]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True,
                            env=dict(os.environ, NO_BROWSER="true"))

    def feed():
        proc.stdin.write(diff)
        proc.stdin.close()

    threading.Thread(target=feed, daemon=True).start()

    text, errors, status = [], [], None
    with open(log_path, "a") as log:
        def out(s):
            log.write(s)
            log.flush()

        for line in proc.stdout:
            try:
                ev = json.loads(line)
            except ValueError:
                out(line)
                continue
            kind = ev.get("type")
            if kind == "init":
                out(f"▶ gemini {ev.get('model', '')}, session {ev.get('session_id', '')}\n\n")
            elif kind == "message" and ev.get("role") == "assistant":
                text.append(ev.get("content", ""))
                out(ev.get("content", ""))
            elif kind == "tool_use":
                if text and not text[-1].endswith("\n\n"):
                    text.append("\n\n")
                out(f"\n⚙ {ev.get('tool_name')} {summarize(ev.get('parameters'))}\n")
            elif kind == "tool_result":
                first = (ev.get("output") or "").strip().splitlines()[:1]
                mark = "✓" if ev.get("status") == "success" else "✗"
                out(f"  {mark} {first[0][:120] if first else ''}\n")
            elif kind == "error":
                errors.append(ev.get("message", ""))
                out(f"\n✗ {ev.get('severity', 'error')}: {ev.get('message', '')}\n")
            elif kind == "result":
                status = ev.get("status")
                stats = ev.get("stats") or {}
                seconds = (stats.get("duration_ms") or 0) / 1000
                out(f"\n\n■ {status}, {stats.get('total_tokens', '?')} tokens, {seconds:.0f} s\n")

    rc = proc.wait()
    if rc != 0 or status != "success" or errors:
        nvim_log("finish", log_path, "failed")
        for e in errors:
            print(f"gemini-review: {e}", file=sys.stderr)
        sys.exit(f"gemini-review: gemini ended with exit code {rc}, status {status}")
    nvim_log("finish", log_path, "0")
    print("".join(text).strip())


if __name__ == "__main__":
    main()
