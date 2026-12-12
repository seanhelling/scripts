# shellcheck shell=bash
# Helpers shared by install.sh and bin/shellupdate. Sourced, never executed.
# Must stay compatible with bash 3.2 (stock macOS).

QUIET="${QUIET:-false}"
VERBOSE="${VERBOSE:-false}"
DEBUG="${DEBUG:-false}"

scripts_home() {
    printf '%s\n' "${SCRIPTS_HOME:-$HOME/.local/share/scripts}"
}

# Colour codes only when writing to a terminal.
_tag() {
    # $1 = colour code, $2 = label, $3 = fd to test
    if [ -t "$3" ]; then
        printf '[\033[%sm%s\033[0m]' "$1" "$2"
    else
        printf '[%s]' "$2"
    fi
}

msg_info()  { [ "$QUIET" = true ] || printf '%s %s\n' "$(_tag 36 INFO 1)" "$*"; }
msg_done()  { [ "$QUIET" = true ] || printf '%s %s\n' "$(_tag 32 DONE 1)" "$*"; }
msg_debug() { [ "$DEBUG" = true ] && printf '%s %s\n' "$(_tag 90 DBUG 2)" "$*" >&2; return 0; }
msg_warn()  { [ "$QUIET" = true ] || printf '%s %s\n' "$(_tag 33 WARN 2)" "$*" >&2; }
msg_fail()  { printf '%s %s\n' "$(_tag 31 FAIL 2)" "$*" >&2; }

# git pull --ff-only in <dir>, unless SCRIPTS_NO_PULL=1.
pull_checkout() {
    if [ "${SCRIPTS_NO_PULL:-}" = 1 ]; then
        msg_debug "SCRIPTS_NO_PULL=1: not pulling $1"
        return 0
    fi
    local err
    if ! err="$(git -C "$1" pull --ff-only -q 2>&1)"; then
        msg_fail "update failed: $(printf '%s\n' "$err" | head -n 1)"
        return 1
    fi
}

# Symlink every file in <checkout>/bin into <basedir>.
# Never replaces a file or a foreign link unless [force] is given.
# Removes our links whose targets no longer exist.
# Prints: linked=N skipped=N removed=N   (linked = new links only)
link_bin() {
    local src="$1/bin" dest="$2" force="${3:-}"
    local f name target current linked=0 skipped=0 removed=0
    mkdir -p "$dest"
    for f in "$src"/* "$src"/.[!.]*; do
        [ -f "$f" ] || continue
        name="${f##*/}"
        target="$dest/$name"
        if [ -L "$target" ]; then
            current="$(readlink "$target")"
            [ "$current" = "$f" ] && continue
            case "$current" in
                "$src"/*) ;;
                *)
                    if [ -z "$force" ]; then
                        msg_warn "skipping $target: it links to $current (use --force to replace)"
                        skipped=$((skipped + 1))
                        continue
                    fi
                    ;;
            esac
            rm -f "$target"
        elif [ -e "$target" ]; then
            if [ -z "$force" ] || [ -d "$target" ]; then
                msg_warn "skipping $target: a file with that name already exists (use --force to replace)"
                skipped=$((skipped + 1))
                continue
            fi
            rm -f "$target"
        fi
        ln -s "$f" "$target"
        linked=$((linked + 1))
    done
    for target in "$dest"/* "$dest"/.[!.]*; do
        [ -L "$target" ] || continue
        current="$(readlink "$target")"
        case "$current" in
            "$src"/*)
                if [ ! -e "$current" ]; then
                    rm -f "$target"
                    removed=$((removed + 1))
                fi
                ;;
        esac
    done
    printf 'linked=%s skipped=%s removed=%s\n' "$linked" "$skipped" "$removed"
}

# Remove only the links in <basedir> that point into <checkout>/bin.
unlink_bin() {
    local src="$1/bin" dest="$2" target removed=0
    for target in "$dest"/* "$dest"/.[!.]*; do
        [ -L "$target" ] || continue
        case "$(readlink "$target")" in
            "$src"/*)
                rm -f "$target"
                removed=$((removed + 1))
                ;;
        esac
    done
    printf 'removed=%s\n' "$removed"
}
