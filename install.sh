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
Usage: install.sh [--no-deps] [--no-path] [--install-deps] [--branch B]

  --no-deps        Do not check for (or offer to install) tools the scripts use
  --install-deps   Install missing tools with apt-get without asking (uses sudo)
  --no-path        Do not add ~/.bin to PATH in ~/.profile and ~/.bashrc
  --branch B       Install from branch B instead of main
EOF
}

fail() {
    printf '[FAIL] %s\n' "$*" >&2
    exit 1
}

check_deps=true
install_deps=false
add_path=true
branch=main
while [ $# -gt 0 ]; do
    case "$1" in
        --no-deps) check_deps=false ;;
        --install-deps) install_deps=true ;;
        --no-path) add_path=false ;;
        --branch)
            [ $# -ge 2 ] && [ -n "$2" ] || fail "--branch needs a branch name"
            branch="$2"
            shift
            ;;
        -h | --help) usage; exit 0 ;;
        *) usage >&2; fail "unknown option: $1" ;;
    esac
    shift
done

command -v git >/dev/null 2>&1 || fail "git is required; install it and re-run."

# Bring an existing checkout to branch $2 (fast-forward only). Refuses, changing
# nothing, if tracked files have local changes and a switch is needed.
update_checkout() {
    local dir="$1" want="$2" cur
    cur="$(git -C "$dir" branch --show-current)"
    if [ "$cur" != "$want" ]; then
        if [ -n "$(git -C "$dir" status --porcelain --untracked-files=no)" ]; then
            fail "cannot switch $dir to branch $want: it has local changes"
        fi
        git -C "$dir" fetch -q origin "$want" || fail "could not fetch branch $want"
        if git -C "$dir" show-ref --verify --quiet "refs/heads/$want"; then
            git -C "$dir" checkout -q "$want" || fail "could not switch to branch $want"
        else
            git -C "$dir" checkout -q -b "$want" --track "origin/$want" || fail "could not switch to branch $want"
        fi
    fi
    git -C "$dir" pull --ff-only -q || fail "could not update $dir"
}

if [ -d "$SCRIPTS_HOME/.git" ]; then
    update_checkout "$SCRIPTS_HOME" "$branch"
elif [ -e "$SCRIPTS_HOME" ]; then
    fail "$SCRIPTS_HOME exists but is not a git checkout; move it aside and re-run."
else
    mkdir -p "$(dirname "$SCRIPTS_HOME")"
    git clone -q --branch "$branch" "$SCRIPTS_REPO" "$SCRIPTS_HOME" || fail "could not clone $SCRIPTS_REPO (branch $branch)"
fi

if ! $check_deps; then
    "$SCRIPTS_HOME/bin/shellupdate" --no-pull --no-deps || fail "linking scripts failed"
elif $install_deps; then
    "$SCRIPTS_HOME/bin/shellupdate" --no-pull --install-deps || fail "linking scripts failed"
else
    "$SCRIPTS_HOME/bin/shellupdate" --no-pull || fail "linking scripts failed"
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
