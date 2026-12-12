# shellcheck shell=bash
# Tests for install.sh.

setup_install() {
    sandbox
    make_origin
    # A minimal PATH without ~/.bin, as on a fresh machine.
    export PATH="/usr/bin:/bin"
    export SHELL=/bin/bash
}

bin_on_path_after_sourcing() {
    # shellcheck disable=SC1090,SC1091
    ( . "$1" >/dev/null 2>&1; case ":$PATH:" in *":$HOME/.bin:"*) exit 0 ;; esac; exit 1 )
}

test_fresh_install() {
    setup_install
    bash "$REPO_ROOT/install.sh" --no-deps
    [ -d "$SCRIPTS_HOME/.git" ] || _fail "no checkout at $SCRIPTS_HOME"
    assert_link_to "$HOME/.bin/sslcheck" "$SCRIPTS_HOME/bin/sslcheck"
}

test_works_when_piped() {
    setup_install
    bash -s -- --no-deps < "$REPO_ROOT/install.sh"
    assert_link_to "$HOME/.bin/hr" "$SCRIPTS_HOME/bin/hr"
}

test_path_block_added() {
    setup_install
    bash "$REPO_ROOT/install.sh" --no-deps
    assert_contains "$HOME/.profile" "# >>> scripts >>>"
    assert_contains "$HOME/.bashrc" "# >>> scripts >>>"
    bin_on_path_after_sourcing "$HOME/.profile" || _fail "sourcing ~/.profile does not put ~/.bin on PATH"
}

test_path_block_not_duplicated() {
    setup_install
    bash "$REPO_ROOT/install.sh" --no-deps
    bash "$REPO_ROOT/install.sh" --no-deps
    assert_count "$HOME/.profile" "# >>> scripts >>>" 1
    assert_count "$HOME/.bashrc" "# >>> scripts >>>" 1
}

test_no_path_flag() {
    setup_install
    bash "$REPO_ROOT/install.sh" --no-deps --no-path
    assert_no_file "$HOME/.profile"
    assert_no_file "$HOME/.bashrc"
}

test_never_touches_zsh_files() {
    setup_install
    export SHELL=/bin/zsh
    local out
    out="$(bash "$REPO_ROOT/install.sh" --no-deps 2>&1)"
    assert_no_file "$HOME/.zshrc"
    assert_no_file "$HOME/.zshenv"
    case "$out" in *".bin"*) ;; *) _fail "no PATH hint for zsh users: $out" ;; esac
}

test_refuses_non_git_dir() {
    setup_install
    mkdir -p "$SCRIPTS_HOME"
    printf 'keep\n' > "$SCRIPTS_HOME/keep.txt"
    local rc=0
    bash "$REPO_ROOT/install.sh" --no-deps >/dev/null 2>&1 || rc=$?
    [ "$rc" -ne 0 ] || _fail "expected failure when SCRIPTS_HOME is not a checkout"
    assert_file "$SCRIPTS_HOME/keep.txt"
}
