---
name: gemini-review
description: Second review of a change by Gemini through the Antigravity CLI (gemini-review command). Use when Paul asks for Gemini to look at, review or check a change, and as an extra final review before opening a pull request for a non-trivial change.
---

# Gemini as second reviewer

`gemini-review` asks Gemini, through the Antigravity CLI (`agy`), to review the diff of the current
branch. Gemini runs on a throwaway git worktree with the same working tree, so a file it writes never
reaches the repository, and commands that need approval are denied because nobody can approve them
in print mode. While it runs, its messages and tool calls stream into the nvim log pane, so Paul can
follow along. The command prints Gemini's findings on stdout when it is done.

## Running it

Run it from inside the repository:

    gemini-review [--base <ref>] [--focus "<what to look at>"] [--model <model>]

- `--base` defaults to `origin/main`, else `origin/master`. Fetch first.
- The diff is the working tree against the merge base, so uncommitted changes to tracked files are
  included. New files are not: commit them or `git add -N` them first.
- Give `--focus` when the change has a known risk, for example "the retry loop in sync.go".
- A review takes a minute or more. Run it with a timeout of at least ten minutes.

## Handling the findings

Gemini's findings are claims, not facts. Check each one against the code before acting on it:

- Confirmed critical or important findings are fixed like any other bug, with a test that fails first.
- Findings that do not hold are not fixed. Tell Paul which ones you rejected and why, in one line each.
- Minor findings go to Paul as a list. Do not fix them unasked.

Never pass Gemini's output on to Paul as your own review, and never let Gemini change files.

## When it fails

- `agy` says it is not signed in: ask Paul to open it once in nvim (`<leader>GG`) and sign in with
  Google. Do not try to log in yourself.
- A quota or rate-limit error: tell Paul and carry on without the Gemini review.
