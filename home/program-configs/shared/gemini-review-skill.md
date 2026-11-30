---
name: gemini-review
description: Second review of a change by Gemini, read-only, through the gemini-review command. Use when Paul asks for Gemini to look at, review or check a change, and as an extra final review before opening a pull request for a non-trivial change.
---

# Gemini as second reviewer

`gemini-review` sends the diff of the current branch to Gemini CLI in plan mode (read-only). Gemini
may read files in the repository for context and cannot change anything. While it runs, its messages
and tool calls stream into the nvim log pane, so Paul can follow along. The command prints Gemini's
findings on stdout when it is done.

## Running it

Run it from the repository root:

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

- A login or authentication error means Gemini has no valid Google login on this machine. Ask Paul
  to open Gemini once in nvim (`<leader>G`) and sign in. Do not try to log in yourself.
- A quota or rate-limit error: tell Paul and carry on without the Gemini review.
