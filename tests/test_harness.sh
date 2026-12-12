# shellcheck shell=bash
# Self-tests for the test harness (tests/run + tests/lib.sh).

test_sandbox_is_isolated() {
    local orig="$HOME"
    sandbox
    [ "$HOME" != "$orig" ] || _fail "HOME unchanged: $HOME"
    case "$HOME" in *" "*) ;; *) _fail "sandbox HOME has no space: $HOME" ;; esac
    [ -d "$HOME" ] || _fail "sandbox HOME missing: $HOME"
}

test_make_origin_is_clonable() {
    sandbox
    make_origin
    git clone -q "$SCRIPTS_REPO" "$SANDBOX/c"
    assert_file "$SANDBOX/c/tests/lib.sh"
}

test_assert_same_bytes_detects_difference() {
    sandbox
    printf 'a' > "$SANDBOX/one"
    printf 'b' > "$SANDBOX/two"
    if assert_same_bytes "$SANDBOX/one" "$SANDBOX/two" 2>/dev/null; then
        _fail "assert_same_bytes accepted different files"
    fi
}
