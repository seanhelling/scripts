#!/usr/bin/env bash
# Install (or update) the scripts package.
#
#   curl -fsSL https://raw.githubusercontent.com/seanhelling/scripts/main/install.sh | bash
#   curl -fsSL …/install.sh | bash -s -- --no-deps
#
# Clones the repo to $SCRIPTS_HOME (default ~/.local/share/scripts), links its
# scripts into ~/.bin, and makes sure ~/.bin is on PATH for bash. It never
# writes zsh startup files: the terminal setup owns those.

SCRIPTS_HOME="${SCRIPTS_HOME:-$HOME/.local/share/scripts}"
SCRIPTS_REPO="${SCRIPTS_REPO:-https://github.com/seanhelling/scripts.git}"
BIN_DIR="$HOME/.bin"
# Fail rather than prompt for credentials (stdin may be the curl pipe).
export GIT_TERMINAL_PROMPT=0

usage() {
    cat <<'EOF'
Usage: install.sh [--no-deps] [--no-path]

  --no-deps   Do not check for (or offer to install) tools the scripts use
  --no-path   Do not add ~/.bin to PATH in ~/.profile and ~/.bashrc
EOF
}

fail() {
    printf '[FAIL] %s\n' "$*" >&2
    exit 1
}

check_deps=true
add_path=true
while [ $# -gt 0 ]; do
    case "$1" in
        --no-deps) check_deps=false ;;
        --no-path) add_path=false ;;
        -h | --help) usage; exit 0 ;;
        *) usage >&2; fail "unknown option: $1" ;;
    esac
    shift
done

command -v git >/dev/null 2>&1 || fail "git is required; install it and re-run."

if [ -d "$SCRIPTS_HOME/.git" ]; then
    git -C "$SCRIPTS_HOME" pull --ff-only -q || fail "could not update $SCRIPTS_HOME"
elif [ -e "$SCRIPTS_HOME" ]; then
    fail "$SCRIPTS_HOME exists but is not a git checkout; move it aside and re-run."
else
    mkdir -p "$(dirname "$SCRIPTS_HOME")"
    git clone -q "$SCRIPTS_REPO" "$SCRIPTS_HOME" || fail "could not clone $SCRIPTS_REPO"
fi

if $check_deps; then
    "$SCRIPTS_HOME/bin/shellupdate" --no-pull || fail "linking scripts failed"
else
    "$SCRIPTS_HOME/bin/shellupdate" --no-pull --no-deps || fail "linking scripts failed"
fi

bin_on_path() {
    case ":$PATH:" in *":$BIN_DIR:"*) return 0 ;; esac
    return 1
}

added=""
if $add_path && ! bin_on_path; then
    # Bash login shells read ~/.bash_profile instead of ~/.profile when it
    # exists (common on macOS), so add the block there too in that case.
    for rc in "$HOME/.profile" "$HOME/.bashrc" "$HOME/.bash_profile"; do
        case "$rc" in */.bash_profile) [ -f "$rc" ] || continue ;; esac
        if grep -qF '# >>> scripts >>>' "$rc" 2>/dev/null; then
            continue
        fi
        # The PATH line is written literally; it expands when the shell starts.
        # shellcheck disable=SC2016
        printf '\n# >>> scripts >>>\ncase ":$PATH:" in *":$HOME/.bin:"*) ;; *) PATH="$HOME/.bin:$PATH" ;; esac\n# <<< scripts <<<\n' >> "$rc"
        added="$added ~/${rc##*/}"
    done
fi
if [ -n "$added" ]; then
    printf 'Added ~/.bin to PATH in%s; open a new shell to pick it up.\n' "$added"
fi

if ! bin_on_path && [ "$(basename "${SHELL:-}")" = zsh ]; then
    printf 'Note: ~/.bin is not on PATH for zsh. The terminal setup adds it; otherwise put this in ~/.zshenv:\n'
    # shellcheck disable=SC2016
    printf '    export PATH="$PATH:$HOME/.bin"\n'
fi

printf 'Scripts installed in %s. Update any time with: shellupdate\n' "$SCRIPTS_HOME"
