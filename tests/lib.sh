# shellcheck shell=bash
# Shared helpers for tests. Sourced by tests/run before each test file.
# Must stay compatible with bash 3.2.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REAL_HOME="${REAL_HOME:-$HOME}"

_fail() {
    echo "ASSERT FAILED: $*" >&2
    return 1
}

# Fresh temp dir with a space in its path; HOME and SCRIPTS_HOME point inside.
sandbox() {
    local tmp="${TMPDIR:-/tmp}"
    SANDBOX="$(mktemp -d "${tmp%/}/scripts test.XXXXXX")"
    export SANDBOX
    trap '_sandbox_cleanup' EXIT
    export HOME="$SANDBOX/home dir"
    mkdir -p "$HOME"
    if [ "$HOME" = "$REAL_HOME" ]; then
        echo "refusing to run: sandbox HOME equals the real HOME" >&2
        exit 99
    fi
    export SCRIPTS_HOME="$HOME/.local/share/scripts"
    unset SCRIPTS_NO_PULL
    # Keep the user's git config (signing, hooks, default branch) out of tests.
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
    export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
}

_sandbox_cleanup() {
    case "$SANDBOX" in
        */"scripts test."*) rm -rf "$SANDBOX" ;;
    esac
}

# Copy the repo's working tree (uncommitted work included) into a fresh git
# repo and point SCRIPTS_REPO at it.
make_origin() {
    local o="$SANDBOX/origin"
    mkdir -p "$o"
    (cd "$REPO_ROOT" && tar --exclude=.git --exclude=.superpowers -cf - .) | (cd "$o" && tar -xf -)
    git -C "$o" init -q -b main
    git -C "$o" add -A
    git -C "$o" commit -q -m "origin"
    export SCRIPTS_REPO="$o"
}

origin_commit() {
    git -C "$SANDBOX/origin" add -A
    git -C "$SANDBOX/origin" commit -q -m "$1"
}

assert_eq() {
    [ "$1" = "$2" ] || _fail "${3:-assert_eq}: expected [$1] got [$2]"
}

assert_file() {
    [ -f "$1" ] || _fail "missing file: $1"
}

assert_no_file() {
    if [ -e "$1" ] || [ -L "$1" ]; then _fail "unexpected file: $1"; fi
}

assert_link_to() {
    [ -L "$1" ] || { _fail "not a symlink: $1"; return 1; }
    local target
    target="$(readlink "$1")"
    [ "$target" = "$2" ] || _fail "link $1 points to [$target], expected [$2]"
}

assert_same_bytes() {
    cmp -s "$1" "$2" || _fail "contents differ: $1 vs $2"
}

assert_contains() {
    grep -qF -- "$2" "$1" || _fail "$1 does not contain [$2]"
}

assert_not_contains() {
    if grep -qF -- "$2" "$1"; then _fail "$1 contains [$2]"; fi
}

assert_count() {
    local n
    n="$(grep -cF -- "$2" "$1" || true)"
    [ "$n" = "$3" ] || _fail "$1: [$2] occurs $n times, expected $3"
}
