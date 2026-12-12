# shellcheck shell=bash
# Guard against GNU-only or bash-4-only constructs in code that must run on
# stock macOS (/bin/bash 3.2, BSD userland).

test_no_gnu_only_constructs() {
    local files f pattern bad=""
    files="install.sh lib/common.sh bin/shellupdate tests/run tests/lib.sh"
    for f in "$REPO_ROOT"/tests/test_*.sh; do
        case "$f" in */test_portability.sh) continue ;; esac
        files="$files tests/${f##*/}"
    done
    for f in $files; do
        [ -f "$REPO_ROOT/$f" ] || { bad="$bad\n  missing: $f"; continue; }
        for pattern in 'grep -P' 'grep -oP' 'readlink -f' 'realpath' 'mkdir --parents' \
                       'mapfile' 'readarray' 'getopt ' 'declare -A' ',,}' '^^}' 'sed -i ' 'readlink -e'; do
            if grep -qF -- "$pattern" "$REPO_ROOT/$f"; then
                bad="$bad\n  $f: $pattern"
            fi
        done
    done
    [ -z "$bad" ] || _fail "non-portable constructs found:$(printf '%b' "$bad")"
}
