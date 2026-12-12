# `scripts` repo (milestone 1) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build, locally, the `scripts` repo. It holds the 41 server scripts, installs with `git clone` plus symlinks into `~/.bin`, and updates with `shellupdate` (`git pull`), with no API involved.

**Architecture:**
- Import the scripts byte-for-byte, then add a small sourced bash library.
- Replace `bin/shellupdate` with a git-based updater.
- Add `install.sh`, which also makes sure `~/.bin` is on `PATH` for bash, but never touches zsh files.

**Tech Stack:** bash (portable to macOS `/bin/bash` 3.2), git, shellcheck. Tests use a plain bash harness.

**Spec:** `docs/superpowers/specs/2026-12-12-scripts-repo-design.md`

**Paths used below:**
- `REPO=/Users/sean/claude/20261212-seanhelling-api-refactor/scripts`
- `SNAP=/Users/sean/claude/20261212-seanhelling-api-refactor/snapshot`. This is a read-only reference copy.

## Global Constraints

- **No changes on host `internal`.** Do not create, push or delete any GitHub repo, and do not add a git remote.
- **No migration code,** and no API shims.
- **Tests never touch the real `$HOME`** and never use the network.
- **Defaults:**
  - `SCRIPTS_HOME` defaults to `$HOME/.local/share/scripts`.
  - `SCRIPTS_REPO` defaults to `https://github.com/seanhelling/scripts.git`.
  - The link directory defaults to `$HOME/.bin`.
  - `SCRIPTS_NO_PULL=1` skips `git pull`.
- **Portability.** New bash code must run on macOS `/bin/bash` 3.2 and Linux. Do not use:
  - `mapfile` or `readarray`
  - `declare -A`
  - `${var,,}`
  - `grep -P`
  - `readlink -f` or `realpath`
  - `mkdir --parents`
  - GNU `getopt`
- **Leave imported scripts alone.** All 40 imported scripts other than `bin/shellupdate` stay byte-identical to `$SNAP/server/shell/`.
- **Never write to `~/.zshrc` or `~/.zshenv`.**
- **Commit message trailer:** `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`

## Review Focus

These are the cases most likely to bite. Each has a test in the task that owns the code.

1. **Stock macOS:** `/bin/bash` 3.2 and BSD userland. Task 3 adds `test_portability.sh`, and CI runs `/bin/bash tests/run` on macOS.
2. **Spaces in `$HOME`.** Every sandbox path contains a space (Task 1, `sandbox`).
3. **Offline or unreachable origin.** `shellupdate` exits non-zero with `update failed` and leaves the links intact. Task 2, `test_pull_failure_leaves_links`.
4. **Running `install.sh` twice.** There must be exactly one `# >>> scripts >>>` block in `~/.profile` and in `~/.bashrc`. Task 3, `test_path_block_not_duplicated`.
5. **A user file already at `~/.bin/<name>`.** It is never overwritten without `--force`. Task 2, `test_regular_file_not_clobbered`.

---

### Task 1: Byte-exact import and test harness

**Files:**
- Create:
  - `bin/*`: all 41 files from `$SNAP/server/shell/` (`cp -p`, including `.bcrc`).
  - `legacy/shell_installers/main` and `legacy/shell_installers/packages`: reference only, deleted in later tasks.
  - `tests/run`, `tests/lib.sh`, `tests/test_harness.sh`

**Interfaces (produced):**
- `tests/run [test_file...]` runs every `tests/test_*.sh`, or only the files given, each in its own `bash` process. Every function whose name starts with `test_` is one test. It prints `PASS <file>:<fn>` or `FAIL <file>:<fn>` and exits non-zero on any failure.
- `tests/lib.sh` provides:
  - `sandbox`: makes a fresh temp dir whose path contains a space. It exports `HOME="$SANDBOX/home dir"` and `SCRIPTS_HOME="$HOME/.local/share/scripts"`, and unsets `SCRIPTS_NO_PULL`. It runs `exit 99` if the new `HOME` equals the original `HOME`.
  - `make_origin`: copies the repo's **working tree**, without `.git`, to `$SANDBOX/origin`, runs `git init` and commits it, then exports `SCRIPTS_REPO="$SANDBOX/origin"`.
  - `origin_commit <msg>`: commits the current state of `$SANDBOX/origin`.
  - `REPO_ROOT`: the absolute path of the repo.
  - Assertions: `assert_eq <expected> <actual> [msg]`, `assert_file`, `assert_no_file`, `assert_link_to <link> <target>`, `assert_same_bytes <a> <b>`, `assert_contains <file> <fixed-string>`, `assert_not_contains`, `assert_count <file> <fixed-string> <n>`.

- [ ] **Step 1: Write `tests/test_harness.sh`** with three tests:
  - `test_sandbox_is_isolated`: the new `HOME` differs from the original, contains a space, and exists.
  - `test_make_origin_is_clonable`: `git clone "$SCRIPTS_REPO"` succeeds.
  - `test_assert_same_bytes_detects_difference`: `assert_same_bytes` fails on two files that differ by one byte.
- [ ] **Step 2: Run it.** Run `bash tests/run tests/test_harness.sh`. Expected: FAIL, because the files are missing.
- [ ] **Step 3: Implement `tests/run` and `tests/lib.sh`.**
- [ ] **Step 4: Run it again.** Expected: 3 PASS.
- [ ] **Step 5: Copy the payloads into place,** following the Files list.
- [ ] **Step 6: Verify the import.** Run `diff -r "$SNAP/server/shell" bin`. Expected: no output, and `ls -A bin | wc -l` prints `41`.
- [ ] **Step 7: Commit** in two commits:
  1. `import: scripts as served by api.seanhelling.com on 2026-12-12`. Payload files only.
  2. `test: add bash test harness`.

---

### Task 2: `lib/common.sh` and git-based `shellupdate`

**Files:**
- Create: `lib/common.sh`, `tests/test_shellupdate.sh`
- Replace: `bin/shellupdate`
- Delete: `legacy/shell_installers/packages`

**Interfaces:**
- `lib/common.sh` (bash, sourced) provides:
  - `scripts_home()`: echoes `${SCRIPTS_HOME:-$HOME/.local/share/scripts}`.
  - `msg_info`, `msg_done`, `msg_warn` and `msg_fail <text>`, printing `[INFO]`, `[DONE]`, `[WARN]` and `[FAIL]` like `packages`. They honor `QUIET=true`; `msg_fail` always prints, to stderr.
  - `pull_checkout <dir>`: returns 0 without pulling when `SCRIPTS_NO_PULL=1`. Otherwise it runs `git -C <dir> pull --ff-only -q`. On failure it calls `msg_fail "update failed: …"` and returns 1.
  - `link_bin <checkout> <basedir> [force]`: creates or refreshes `<basedir>/<name>` as a link to `<checkout>/bin/<name>`.
    - It skips, with a warning, an existing regular file or a link pointing elsewhere, unless `force` is given.
    - It removes links into `<checkout>/bin/` whose targets are gone.
    - It echoes `linked=N skipped=N removed=N`, where `linked` counts **new** links only.
  - `unlink_bin <checkout> <basedir>`: removes only the links that point into `<checkout>/bin/`.
- `bin/shellupdate [options]`:

  | Option | Effect |
  |---|---|
  | `-v`, `--verbose` | More output |
  | `-d`, `--debug` | Debug output; implies `-v` |
  | `-q`, `--quiet` | No output except errors |
  | `-p`, `--purge` | Unlink and exit 0 |
  | `-b`, `--basedir DIR` | Link directory; default `~/.bin` |
  | `-l`, `--list` | Print the names in `bin/`, sorted, and exit 0 |
  | `-f`, `--force` | Replace conflicting files and links |
  | `--no-pull` | Skip the `git pull` |
  | `--no-deps` | Skip the dependency check |
  | `-h`, `--help` | Show usage |

  - Order of operations: pull, then link, then the dependency check.
  - A pull failure exits 1 **before** any relinking.
  - **Dependency check:** uses the `REQUIREMENTS`/`PACKAGES` arrays copied from `packages`. When something is missing and `apt-get` exists and stdin is a TTY, it asks before running `sudo apt-get install -y`. Otherwise it warns and continues.
  - It finds `lib/common.sh` through its own resolved path, resolving symlinks in a `readlink` loop without `-f`.

- [ ] **Step 1: Write `tests/test_shellupdate.sh`.** Each test runs `sandbox; make_origin; git clone -q "$SCRIPTS_REPO" "$SCRIPTS_HOME"` first, then calls `"$SCRIPTS_HOME/bin/shellupdate" --no-deps -q`.
  - `test_links_every_script`: every name in `bin/` gets a link via `assert_link_to`. Spot-check `.bcrc`, `sslcheck` and `shellupdate`.
  - `test_list_sorted`: the output of `--list` equals `ls -A "$SCRIPTS_HOME/bin" | sort`.
  - `test_idempotent`: a second run with `-v` prints `linked=0`.
  - `test_pulls_new_script`: after adding `bin/newtool` upstream and committing, the next run creates `~/.bin/newtool`.
  - `test_removes_deleted_script`: after deleting `bin/hr` upstream and committing, the next run removes `~/.bin/hr`.
  - `test_regular_file_not_clobbered`: a regular file at `~/.bin/hr` containing `mine` keeps `mine`, and the output contains `WARN`.
  - `test_purge_only_ours`: with `~/.bin/other` linked to `/etc/hosts`, `--purge` removes our links and keeps `other`.
  - `test_pull_failure_leaves_links`: after `git -C "$SCRIPTS_HOME" remote set-url origin "$SANDBOX/nowhere"`, the run exits non-zero, the output contains `update failed`, and `~/.bin/hr` is still a link.
  - `test_dirty_checkout_fails_cleanly`: with a tracked file modified locally and a new commit upstream, the run exits non-zero and the links are unchanged.
- [ ] **Step 2: Run it.** Run `bash tests/run tests/test_shellupdate.sh`. Expected: FAIL. If the old one-liner tries to curl the API, that is a failing test.
- [ ] **Step 3: Implement `lib/common.sh` and `bin/shellupdate`.**
- [ ] **Step 4: Run it again.** Expected: all PASS. `shellcheck lib/common.sh bin/shellupdate` should report nothing.
- [ ] **Step 5: Delete `legacy/shell_installers/packages` and commit:** `shellupdate: update via git pull and symlinks instead of the API`.

---

### Task 3: `install.sh`, PATH, portability guard, CI and README

**Files:**
- Create:
  - `install.sh`
  - `tests/test_install.sh`
  - `tests/test_portability.sh`
  - `.github/workflows/ci.yml`
  - `README.md`
- Delete: `legacy/` (`main`)

**Interfaces:**
- `install.sh [--no-deps] [--no-path]` is a bash script that also works as `curl -fsSL <raw url>/install.sh | bash -s -- …`.
  1. Require `git`.
  2. If `$SCRIPTS_HOME` is missing, clone it. If it is a git checkout, pull it. If it exists but is not a checkout, exit 1 and touch nothing.
  3. Run `"$SCRIPTS_HOME/bin/shellupdate" --no-pull`, adding `--no-deps` if given.
  4. Unless `--no-path`, and if `~/.bin` is not on `PATH`, add this block to `~/.profile` and to `~/.bashrc` (creating the files if missing), only where the marker is not already present:
     ```
     # >>> scripts >>>
     case ":$PATH:" in *":$HOME/.bin:"*) ;; *) PATH="$HOME/.bin:$PATH" ;; esac
     # <<< scripts <<<
     ```
  5. If `basename "$SHELL"` is `zsh` and `~/.bin` is not on `PATH`, print the line to add to zsh, mentioning that the terminal setup provides it.
  6. Print the scripts are installed and how to update (`shellupdate`).
- **CI,** triggered on push and pull request, with a matrix of `ubuntu-latest` and `macos-latest`. It runs:
  1. `shellcheck install.sh lib/common.sh bin/shellupdate tests/run tests/*.sh`
  2. `bash tests/run`, run on macOS as `/bin/bash tests/run`.

- [ ] **Step 1: Write the tests.**
  - `tests/test_install.sh`, each test starting with `sandbox; make_origin; export PATH="/usr/bin:/bin"`:
    - `test_fresh_install`: `bash "$REPO_ROOT/install.sh" --no-deps` exits 0, `$SCRIPTS_HOME/.git` exists, and `~/.bin/sslcheck` is a link.
    - `test_path_block_added`: `~/.profile` and `~/.bashrc` each contain `# >>> scripts >>>`. Sourcing `~/.profile` in a subshell puts `$HOME/.bin` on `PATH`.
    - `test_path_block_not_duplicated`: after running twice, `assert_count ~/.profile '# >>> scripts >>>' 1` holds, and the same for `~/.bashrc`.
    - `test_no_path_flag`: with `--no-path`, there is no `~/.profile`.
    - `test_never_touches_zsh_files`: with `SHELL=/bin/zsh`, there is no `~/.zshrc` or `~/.zshenv` afterwards, and stdout mentions `.bin`.
    - `test_refuses_non_git_dir`: with `$SCRIPTS_HOME` a plain directory containing `keep.txt`, the script exits non-zero and `keep.txt` survives.
  - `tests/test_portability.sh`:
    - `test_no_gnu_only_constructs`: `install.sh`, `lib/common.sh`, `bin/shellupdate` and `tests/*.sh` (excluding this file) contain none of `grep -P`, `readlink -f`, `realpath`, `mkdir --parents`, `mapfile`, `readarray`, `getopt ` or `declare -A`.
- [ ] **Step 2: Run them.** Expected: the install tests FAIL, because `install.sh` is missing.
- [ ] **Step 3: Implement `install.sh`, `ci.yml` and `README.md`.**
  - The README covers the one-line install, `shellupdate` usage, adding a script, and the sibling `terminal` repo.
  - It must state that the GitHub repo is not published yet and that existing machines are not migrated.
- [ ] **Step 4: Run the full suite** with `bash tests/run` and with `/bin/bash tests/run`. Also run `shellcheck` over the CI list. Expected: all clean.
- [ ] **Step 5: Delete `legacy/` and commit:** `install: git-based installer with PATH setup, CI, README`.
