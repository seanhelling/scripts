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

test_bash_profile_gets_block_when_present() {
    setup_install
    printf '# existing\n' > "$HOME/.bash_profile"
    bash "$REPO_ROOT/install.sh" --no-deps
    assert_count "$HOME/.bash_profile" "# >>> scripts >>>" 1
    bin_on_path_after_sourcing "$HOME/.bash_profile" || _fail "sourcing ~/.bash_profile does not put ~/.bin on PATH"
}

test_no_bash_profile_created() {
    setup_install
    bash "$REPO_ROOT/install.sh" --no-deps
    assert_no_file "$HOME/.bash_profile"
}

test_install_git_never_prompts() {
    setup_install
    mkdir -p "$SANDBOX/fakebin"
    # shellcheck disable=SC2016 # expanded by the fake git, not here
    printf '#!/bin/sh\necho "GIT_TERMINAL_PROMPT=${GIT_TERMINAL_PROMPT-unset}" >> "%s/git-env"\nexec %s "$@"\n' "$SANDBOX" "$(command -v git)" > "$SANDBOX/fakebin/git"
    chmod +x "$SANDBOX/fakebin/git"
    PATH="$SANDBOX/fakebin:$PATH" bash "$REPO_ROOT/install.sh" --no-deps >/dev/null
    assert_not_contains "$SANDBOX/git-env" "GIT_TERMINAL_PROMPT=unset"
}

test_no_added_message_when_nothing_added() {
    setup_install
    bash "$REPO_ROOT/install.sh" --no-deps >/dev/null
    local out
    out="$(bash "$REPO_ROOT/install.sh" --no-deps 2>&1)"
    case "$out" in *"Added ~/.bin"*) _fail "claimed to add the PATH block again: $out" ;; esac
}

make_feature_branch() {
    git -C "$SANDBOX/origin" switch -q -c feature
    printf '#!/bin/sh\necho feature\n' > "$SANDBOX/origin/bin/featuretool"
    chmod +x "$SANDBOX/origin/bin/featuretool"
    origin_commit "feature tool"
    git -C "$SANDBOX/origin" switch -q main
}

test_branch_option_clones_branch() {
    setup_install
    make_feature_branch
    bash "$REPO_ROOT/install.sh" --no-deps --branch feature >/dev/null
    assert_eq feature "$(git -C "$SCRIPTS_HOME" branch --show-current)"
    assert_link_to "$HOME/.bin/featuretool" "$SCRIPTS_HOME/bin/featuretool"
}

test_branch_switches_existing_checkout() {
    setup_install
    make_feature_branch
    bash "$REPO_ROOT/install.sh" --no-deps >/dev/null
    assert_eq main "$(git -C "$SCRIPTS_HOME" branch --show-current)"
    bash "$REPO_ROOT/install.sh" --no-deps --branch feature >/dev/null
    assert_eq feature "$(git -C "$SCRIPTS_HOME" branch --show-current)"
    assert_link_to "$HOME/.bin/featuretool" "$SCRIPTS_HOME/bin/featuretool"
}

test_branch_switch_refuses_dirty_checkout() {
    setup_install
    make_feature_branch
    bash "$REPO_ROOT/install.sh" --no-deps >/dev/null
    printf '\n# local edit\n' >> "$SCRIPTS_HOME/bin/hr"
    local out rc=0
    out="$(bash "$REPO_ROOT/install.sh" --no-deps --branch feature 2>&1)" || rc=$?
    [ "$rc" -ne 0 ] || _fail "expected failure switching a dirty checkout"
    case "$out" in *"local changes"*) ;; *) _fail "unclear message: $out" ;; esac
    assert_eq main "$(git -C "$SCRIPTS_HOME" branch --show-current)"
    assert_contains "$SCRIPTS_HOME/bin/hr" "# local edit"
}
