# `scripts`: standalone script package, design

**Date:** 2026-12-12 · **Status:** approved (split from the combined `/sh` design; name `scripts`; fresh history)

## Why

The 41 scripts served under `api.seanhelling.com/sh` (from the server's `shell/` checkout) are a package in their own right. Sean wants to install and maintain them **apart from the terminal setup**, including on machines that will never get that setup, such as bash-only servers. Machines should pull the scripts from GitHub with git, not from the API.

The terminal setup is a sibling repo, `terminal`, with its own design.

## Goals for this milestone

- A local repo `scripts` holding the 41 scripts. They are byte-identical to what the server serves today, apart from `shellupdate`, which is replaced.
- `install.sh`: clones the repo, links the scripts into `~/.bin`, and makes sure `~/.bin` is on `PATH` for bash.
- `shellupdate`: runs `git pull`, re-links, and checks dependencies.
- Tests that run in an isolated `$HOME`, with no network.

## Non-goals

- **Migrating existing machines,** and any API shims.
- **Any change on `internal`.**
- **Creating or pushing `seanhelling/scripts` on GitHub.** A public repo of that name already exists (from 2021) and must be dealt with first; that is Sean's decision.
- **Deleting `seanhelling/shellscripts`.** It is a separate action needing Sean's confirmation. A full mirror backup of both its GitHub and server copies is in `../backups/`.
- **Refactoring the scripts themselves.**
- **Anything in the terminal setup.**

## Anti-goals

The milestone fails, even if it works, if it does any of these:

- touches the real `$HOME` in tests;
- writes to zsh startup files (`~/.zshrc`, `~/.zshenv`), which the terminal repo owns and overwrites;
- silently changes a script.

## Approaches considered

- **A. A git checkout on each machine, updated with `pull` (chosen).** Versioning and rollback come free, and git is already required.
- **B. Per-file downloads from `raw.githubusercontent.com` plus a CI-generated manifest.** Rejected: CI, a manifest, and the CDN cache can serve a mismatched manifest and files.
- **C. Release tarballs.** Rejected: a release ceremony for every one-line fix.

## Design

### Repo layout

```
install.sh              clone/pull, link bin, ensure PATH for bash, dependency check
bin/                    41 scripts, imported from the server working tree (incl. its uncommitted edits)
bin/shellupdate         rewritten: git pull + relink + dependency check
lib/common.sh           messages, pull, link/unlink (bash, sourced)
tests/                  plain bash harness, no extra dependencies
.github/workflows/ci.yml
README.md
```

### Decisions

1. **Fresh history.** Commit 1 is the byte-exact server state, so every later change is a reviewable diff against what is live today.
2. **Names and locations.**
   - The checkout lives at `SCRIPTS_HOME=${SCRIPTS_HOME:-$HOME/.local/share/scripts}`.
   - The source is `SCRIPTS_REPO=${SCRIPTS_REPO:-https://github.com/seanhelling/scripts.git}`.
   - Scripts are linked into `~/.bin`, the directory existing machines and the terminal setup already use.
3. **`PATH`.**
   - If `~/.bin` is not on `PATH`, `install.sh` appends a marked block to `~/.profile` and `~/.bashrc`, creating them if missing:
     ```
     # >>> scripts >>>
     … PATH line …
     # <<< scripts <<<
     ```
     Running it again does not add a second block.
   - It never writes zsh files. When the login shell is zsh and `~/.bin` is not on `PATH`, it prints the line to add instead. The terminal setup's `zshenv` already provides it.
   - `--no-path` skips all of this.
4. **`shellupdate`**
   - Behavior: `git pull --ff-only`, then relink, then a dependency check.
   - Dependency list: `REQUIREMENTS`/`PACKAGES` from the old `packages` installer. It asks before running `apt`. A missing dependency is not fatal.
   - Kept options: list, purge, verbose, quiet, debug, basedir. The URL listing is dropped.
   - `SCRIPTS_NO_PULL=1` or `--no-pull` skips the pull.
   - It never overwrites a file or link it does not own.
5. **Portability.** New code runs on macOS `/bin/bash` 3.2 and Linux. That rules out GNU `getopt`, `mapfile`, `readlink -f` and `grep -P`.

### Constraints

- No credentials appear in any script, and all of them are already public through the API.

## Deferred to the migration milestone

- Turning the API's `/sh` script routes into shims.
- Self-migration of machines that have the old `~/.bin` files.
- Resolving the name clash with the old public `seanhelling/scripts` repo.
- `sslcheck` and `storage` still calling the API's `/ssl` and `/live/storage` routes.
