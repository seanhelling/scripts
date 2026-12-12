# shellcheck shell=bash
# Tests for bin/shellupdate and lib/common.sh.

setup_clone() {
    sandbox
    make_origin
    git clone -q "$SCRIPTS_REPO" "$SCRIPTS_HOME"
}

run_su() {
    "$SCRIPTS_HOME/bin/shellupdate" --no-deps "$@"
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
