import argparse
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time

PROMPT = """You are a second reviewer of a code change. Do not change any file and do not run commands
that change anything; you may read files in this repository to understand the context.

Report real problems only: bugs, security issues, data loss, broken behaviour, inputs the change
does not handle, and places where the change contradicts the repository's own conventions.
Skip style nitpicks.

For each finding give the severity (critical, important or minor), path:line relative to the
repository root, what is wrong, why it matters and a concrete fix. Rank the findings by severity.
If nothing is worth reporting, say so in one line.
{focus}
The change is in the file .gemini-review.diff at the repository root, a unified diff against {base}.
Read it first."""


def git(*args, cwd=None):
    return subprocess.run(
        ["git", *args], check=True, capture_output=True, text=True, errors="replace", cwd=cwd
    ).stdout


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
    for key in ("Path", "AbsolutePath", "DirectoryPath", "SearchPath", "Query", "Pattern", "CommandLine", "Url"):
        if params.get(key):
            return str(params[key])[:160]
    return json.dumps(params)[:160]


def make_worktree(root):
    # agy is not read-only in print mode: it may write files. The review runs on a throwaway copy of
    # the working tree, uncommitted changes included, so whatever it writes never reaches the repository.
    parent = os.environ.get("GEMINI_REVIEW_WORKDIR") or os.path.expanduser("~/.cache/scratch/gemini-review")
    os.makedirs(parent, exist_ok=True)
    tree = tempfile.mkdtemp(prefix="wt-", dir=parent)
    try:
        git("worktree", "add", "--quiet", "--detach", tree, "HEAD", cwd=root)
        patch = subprocess.run(["git", "diff", "--binary", "HEAD"], check=True, capture_output=True, cwd=root).stdout
        if patch:
            subprocess.run(["git", "apply", "--whitespace=nowarn"], input=patch, check=True, cwd=tree)
    except BaseException:
        remove_worktree(root, tree)
        raise
    return tree


def remove_worktree(root, tree):
    subprocess.run(["git", "worktree", "remove", "--force", tree], capture_output=True, cwd=root)
    shutil.rmtree(tree, ignore_errors=True)
    subprocess.run(["git", "worktree", "prune"], capture_output=True, cwd=root)


def run(cmd, tree, log_path):
    text, results = [], []
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace", cwd=tree)
    try:
        read_stream(proc, log_path, text, lambda r: results.append(r))
    except BaseException:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
        raise
    return proc.wait(), (results[-1] if results else None), "".join(text)


def read_stream(proc, log_path, text, on_result):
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
            kind = ev.get("event")
            if kind == "init":
                out(f"▶ antigravity, conversation {ev.get('conversation_id', '')}\n\n")
            elif kind == "step_update":
                su = ev.get("step_update") or {}
                if su.get("step_type") == "agent_response" and su.get("text_delta"):
                    text.append(su["text_delta"])
                    out(su["text_delta"])
                elif su.get("step_type") == "tool":
                    info = su.get("tool_info") or {}
                    name = su.get("tool_name") or info.get("name")
                    state = su.get("state")
                    if state == "ACTIVE":
                        out(f"\n⚙ {name} {summarize(info.get('parameters'))}\n")
                    elif state == "DONE":
                        out("  ✓\n")
                    elif state == "ERROR":
                        msg = ((info.get("error") or {}).get("message") or "").strip().splitlines()[:1]
                        out(f"  ✗ {msg[0][:140] if msg else ''}\n")
            elif kind == "result":
                result = ev.get("result") or {}
                on_result(result)
                usage = result.get("usage") or {}
                out(f"\n\n■ {result.get('status')}, {usage.get('total_tokens', '?')} tokens, "
                    f"{result.get('duration_seconds') or 0:.0f} s\n")


def main():
    ap = argparse.ArgumentParser(prog="gemini-review", description="Second review of the current change by Gemini (Antigravity CLI).")
    ap.add_argument("--base", help="branch or commit to diff against (default: origin/main or origin/master)")
    ap.add_argument("--focus", default="", help="what Gemini should pay particular attention to")
    ap.add_argument("--model", help="model for agy")
    a = ap.parse_args()

    root = git("rev-parse", "--show-toplevel").strip()
    base = a.base or default_base()
    diff = git("diff", git("merge-base", base, "HEAD").strip())
    if not diff.strip():
        sys.exit(f"gemini-review: no changes against {base}")

    state = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
    os.makedirs(os.path.join(state, "nvim-log"), exist_ok=True)
    log_path = os.path.join(state, "nvim-log", f"{time.strftime('%Y%m%d-%H%M%S')}-{os.getpid()}-gemini-review.log")
    open(log_path, "w").close()
    nvim_log("show", log_path, f"gemini review against {base}")

    prompt = PROMPT.format(base=base, focus=f"\nFocus: {a.focus}\n" if a.focus else "")
    cmd = [os.environ["AGY_BIN"], "-p", prompt, "--output-format", "stream-json"]
    if a.model:
        cmd += ["--model", a.model]

    for sig in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, lambda signum, frame: sys.exit(128 + signum))

    succeeded = False
    try:
        tree = make_worktree(root)
        try:
            with open(os.path.join(tree, ".gemini-review.diff"), "w") as f:
                f.write(diff)
            rc, result, streamed = run(cmd, tree, log_path)
        finally:
            remove_worktree(root, tree)

        response = ((result or {}).get("response") or streamed).replace(tree, root).strip()
        if rc != 0 or (result or {}).get("status") != "SUCCESS" or not response:
            if result and result.get("error"):
                print(f"gemini-review: {result['error']}", file=sys.stderr)
            sys.exit(f"gemini-review: agy ended with exit code {rc}, status {(result or {}).get('status')}")
        succeeded = True
    finally:
        nvim_log("finish", log_path, "0" if succeeded else "failed")
    print(response)


if __name__ == "__main__":
    main()
