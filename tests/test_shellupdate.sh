# shellcheck shell=bash
# Tests for bin/shellupdate and lib/common.sh.

setup_clone() {
    sandbox
    make_origin
    git clone -q "$SCRIPTS_REPO" "$SCRIPTS_HOME"
}

run_su() {
    # Run under the same bash as the test (so /bin/bash tests/run really tests 3.2).
    "$BASH" "$SCRIPTS_HOME/bin/shellupdate" --no-deps "$@"
}

test_links_every_script() {
    setup_clone
    run_su -q
    local f name
    for f in "$SCRIPTS_HOME"/bin/* "$SCRIPTS_HOME"/bin/.[!.]*; do
        name="$(basename "$f")"
        assert_link_to "$HOME/.bin/$name" "$SCRIPTS_HOME/bin/$name"
    done
    assert_link_to "$HOME/.bin/.bcrc" "$SCRIPTS_HOME/bin/.bcrc"
    assert_link_to "$HOME/.bin/sslcheck" "$SCRIPTS_HOME/bin/sslcheck"
    assert_link_to "$HOME/.bin/shellupdate" "$SCRIPTS_HOME/bin/shellupdate"
}

test_linked_scripts_are_executable() {
    setup_clone
    run_su -q
    local f
    for f in "$HOME"/.bin/*; do
        [ -x "$f" ] || _fail "not executable: $f"
    done
}

test_list_sorted() {
    setup_clone
    local expected actual
    # shellcheck disable=SC2012 # plain script names
    expected="$(ls -A "$SCRIPTS_HOME/bin" | sort)"
    actual="$(run_su --list)"
    assert_eq "$expected" "$actual" "--list output"
}

test_idempotent() {
    setup_clone
    run_su -q
    local out
    out="$(run_su -v 2>&1)"
    case "$out" in *"linked=0"*) ;; *) _fail "second run did not report linked=0: $out" ;; esac
}

test_pulls_new_script() {
    setup_clone
    run_su -q
    printf '#!/bin/sh\necho new\n' > "$SANDBOX/origin/bin/newtool"
    chmod +x "$SANDBOX/origin/bin/newtool"
    origin_commit "add newtool"
    run_su -q
    assert_link_to "$HOME/.bin/newtool" "$SCRIPTS_HOME/bin/newtool"
}

test_removes_deleted_script() {
    setup_clone
    run_su -q
    git -C "$SANDBOX/origin" rm -q bin/hr
    origin_commit "remove hr"
    run_su -q
    assert_no_file "$HOME/.bin/hr"
}

test_regular_file_not_clobbered() {
    setup_clone
    mkdir -p "$HOME/.bin"
    printf 'mine\n' > "$HOME/.bin/hr"
    local out
    out="$(run_su 2>&1)"
    [ ! -L "$HOME/.bin/hr" ] || _fail "regular file was replaced by a link"
    assert_eq "mine" "$(cat "$HOME/.bin/hr")"
    case "$out" in *WARN*) ;; *) _fail "no WARN about the conflict: $out" ;; esac
}

test_purge_only_ours() {
    setup_clone
    run_su -q
    ln -s /etc/hosts "$HOME/.bin/other"
    run_su -q --purge
    assert_no_file "$HOME/.bin/hr"
    assert_no_file "$HOME/.bin/shellupdate"
    assert_link_to "$HOME/.bin/other" /etc/hosts
}

test_pull_failure_leaves_links() {
    setup_clone
    run_su -q
    git -C "$SCRIPTS_HOME" remote set-url origin "$SANDBOX/nowhere"
    local out rc=0
    out="$(run_su -q 2>&1)" || rc=$?
    [ "$rc" -ne 0 ] || _fail "expected non-zero exit when origin is unreachable"
    case "$out" in *"update failed"*) ;; *) _fail "missing 'update failed': $out" ;; esac
    assert_link_to "$HOME/.bin/hr" "$SCRIPTS_HOME/bin/hr"
}

test_dirty_checkout_fails_cleanly() {
    setup_clone
    run_su -q
    printf '\n# local edit\n' >> "$SCRIPTS_HOME/bin/hr"
    # Upstream touches the same file (so a fast-forward cannot apply) and adds a script.
    printf '\n# upstream edit\n' >> "$SANDBOX/origin/bin/hr"
    printf '#!/bin/sh\n' > "$SANDBOX/origin/bin/newtool"
    origin_commit "upstream change"
    local rc=0
    run_su -q >/dev/null 2>&1 || rc=$?
    [ "$rc" -ne 0 ] || _fail "expected non-zero exit for a dirty checkout"
    assert_no_file "$HOME/.bin/newtool"
    assert_link_to "$HOME/.bin/hr" "$SCRIPTS_HOME/bin/hr"
}

test_unwritable_basedir_fails() {
    setup_clone
    mkdir -p "$SANDBOX/ro"
    chmod 555 "$SANDBOX/ro"
    local out rc=0
    out="$(run_su -b "$SANDBOX/ro" 2>&1)" || rc=$?
    chmod 755 "$SANDBOX/ro"
    [ "$rc" -ne 0 ] || _fail "expected non-zero exit when links cannot be created: $out"
    case "$out" in *"Scripts up to date"*) _fail "reported success: $out" ;; esac
}

test_basedir_is_a_file_fails() {
    setup_clone
    printf 'x\n' > "$SANDBOX/notadir"
    local rc=0
    run_su -b "$SANDBOX/notadir" >/dev/null 2>&1 || rc=$?
    [ "$rc" -ne 0 ] || _fail "expected non-zero exit when the basedir is a file"
}

test_ignores_generic_env_flags() {
    setup_clone
    local out
    out="$(VERBOSE=1 DEBUG=true QUIET=yes run_su 2>&1)"
    case "$out" in *"command not found"*) _fail "env VERBOSE leaked: $out" ;; esac
    case "$out" in *DBUG*) _fail "env DEBUG leaked: $out" ;; esac
    case "$out" in *"Scripts up to date"*) ;; *) _fail "env QUIET leaked (no normal output): $out" ;; esac
}

test_git_never_prompts() {
    setup_clone
    mkdir -p "$SANDBOX/fakebin"
    # shellcheck disable=SC2016 # expanded by the fake git, not here
    printf '#!/bin/sh\necho "GIT_TERMINAL_PROMPT=${GIT_TERMINAL_PROMPT-unset}" >> "%s/git-env"\nexec %s "$@"\n' "$SANDBOX" "$(command -v git)" > "$SANDBOX/fakebin/git"
    chmod +x "$SANDBOX/fakebin/git"
    PATH="$SANDBOX/fakebin:$PATH" run_su -q
    assert_contains "$SANDBOX/git-env" "GIT_TERMINAL_PROMPT=0"
    assert_not_contains "$SANDBOX/git-env" "GIT_TERMINAL_PROMPT=unset"
}

test_deps_warns_without_prompt() {
    setup_clone
    local fb="$SANDBOX/minbin" t out
    mkdir -p "$fb"
    for t in git sort tr ls readlink dirname mkdir ln rm head basename cat; do
        ln -s "$(command -v "$t")" "$fb/$t"
    done
    printf '#!/bin/sh\nexit 0\n' > "$fb/apt-get"   # an apt system; never run without a terminal
    chmod +x "$fb/apt-get"
    out="$(PATH="$fb" "$BASH" "$SCRIPTS_HOME/bin/shellupdate" </dev/null 2>&1)"
    case "$out" in *WARN*jq*) ;; *) _fail "no warning about missing tools: $out" ;; esac
    case "$out" in *"apt-get now"*) _fail "prompted without a terminal: $out" ;; esac
    case "$out" in *"run shellupdate in a terminal"*) ;; *) _fail "no hint on how to get the install offer: $out" ;; esac
    case "$out" in *"Scripts up to date"*) ;; *) _fail "missing tools should not be fatal: $out" ;; esac
}

test_foreign_link_kept_without_force() {
    setup_clone
    mkdir -p "$HOME/.bin"
    ln -s /etc/hosts "$HOME/.bin/hr"
    run_su -q 2>/dev/null
    assert_link_to "$HOME/.bin/hr" /etc/hosts
}

test_force_replaces_file_and_foreign_link() {
    setup_clone
    mkdir -p "$HOME/.bin"
    printf 'mine\n' > "$HOME/.bin/hr"
    ln -s /etc/hosts "$HOME/.bin/sri"
    run_su -q --force
    assert_link_to "$HOME/.bin/hr" "$SCRIPTS_HOME/bin/hr"
    assert_link_to "$HOME/.bin/sri" "$SCRIPTS_HOME/bin/sri"
}

test_basedir_option() {
    setup_clone
    run_su -q --basedir "$SANDBOX/other bin"
    assert_link_to "$SANDBOX/other bin/hr" "$SCRIPTS_HOME/bin/hr"
    assert_no_file "$HOME/.bin/hr"
}

test_deps_hint_without_apt() {
    setup_clone
    local fb="$SANDBOX/minbin" t out
    mkdir -p "$fb"
    for t in git sort tr ls readlink dirname mkdir ln rm head basename cat; do
        ln -s "$(command -v "$t")" "$fb/$t"
    done
    out="$(PATH="$fb" "$BASH" "$SCRIPTS_HOME/bin/shellupdate" </dev/null 2>&1)"
    case "$out" in *"package manager"*) ;; *) _fail "no hint for systems without apt-get: $out" ;; esac
    case "$out" in *"run shellupdate in a terminal"*) _fail "apt hint shown without apt-get: $out" ;; esac
}

test_install_deps_runs_apt_without_prompt() {
    setup_clone
    local fb="$SANDBOX/minbin" t out
    mkdir -p "$fb"
    for t in git sort tr ls readlink dirname mkdir ln rm head basename cat; do
        ln -s "$(command -v "$t")" "$fb/$t"
    done
    printf '#!/bin/sh\nexit 0\n' > "$fb/apt-get"
    # shellcheck disable=SC2016 # expanded by the stub
    printf '#!/bin/sh\necho "$*" >> "%s/sudo-log"\n' "$SANDBOX" > "$fb/sudo"
    chmod +x "$fb/apt-get" "$fb/sudo"
    out="$(PATH="$fb" "$BASH" "$SCRIPTS_HOME/bin/shellupdate" --install-deps </dev/null 2>&1)"
    assert_file "$SANDBOX/sudo-log"
    case "$(cat "$SANDBOX/sudo-log")" in "apt-get install -y "*jq*) ;; *) _fail "unexpected apt call: $(cat "$SANDBOX/sudo-log")" ;; esac
    case "$out" in *"apt-get now"*) _fail "asked instead of installing: $out" ;; esac
    case "$out" in *WARN*) _fail "warned about tools it is installing: $out" ;; esac
    case "$out" in *"Installing"*jq*) ;; *) _fail "did not say what it installs: $out" ;; esac
}

test_package_names_current() {
    local f="$REPO_ROOT/bin/shellupdate" line
    assert_contains "$f" "netcat-openbsd"
    assert_contains "$f" "bind9-dnsutils"
    assert_contains "$f" "7zip"
    line="$(grep '^PACKAGES=' "$f")"
    case " $line " in *" netcat "*|*" dnsutils "*|*p7zip-full*) _fail "virtual package names in: $line" ;; esac
}
