#!/bin/bash
set -eu
export LC_ALL=C
config=/etc/mounter/shares_list.cfg
credentials=/etc/mounter/credentials.d
sources=()
targets=()
options=()
declare -a owned=()

die() { echo "$*" >&2; exit 2; }

share() {
    (( $# == 3 || $# == 4 )) || die "Expected share SOURCE TARGET CREDENTIALS [ro|rw]"
    local src=$1 dest=$2 key=$3 mode=${4:-ro} other
    [[ $src =~ ^//[^/[:space:]]+/[^/]+$ && $src != *$'\n'* ]] || die "Expected //server/share"
    [[ $dest == /* && $dest != */ && $dest != *$'\n'* && $(realpath -ms -- "$dest") == "$dest" ]] ||
        die "Expected a normalized absolute mount point: $dest"
    [[ $mode == ro || $mode == rw ]] || die "Invalid access mode"
    [[ $key =~ ^[a-zA-Z0-9_-][a-zA-Z0-9._-]*$ ]] || die "Invalid credentials filename"
    local file="$credentials/$key"
    [[ -f $file && ! -L $file && $(stat -c %u:%a -- "$file") == 0:600 ]] ||
        die "Expected root-owned credentials with mode 600: $file"
    for other in "${targets[@]}"; do
        [[ $dest != "$other" && $dest != "$other/"* && $other != "$dest/"* ]] ||
            die "Duplicate or nested mount point: $dest"
    done
    sources+=("$src")
    targets+=("$dest")
    options+=("credentials=$file,$mode,nosuid,nodev,noexec,forceuid,forcegid,iocharset=utf8")
}

# Only create the final directory, below a trusted local path.
protected_path() {
    local path=$1 uid mode
    while [[ $path != / && -n $path ]]; do
        [[ -d $path && ! -L $path ]] || return 1
        read -r uid mode < <(stat -c '%u %a' -- "$path") || return 1
        (( uid == 0 && (8#$mode & 0022) == 0 )) || return 1
        path=${path%/*}
    done
}

# Read the kernel mount table without accessing a potentially stalled share.
mount_id() {
    local path=$1
    path=${path//\\/\\134}
    path=${path// /\\040}
    path=${path//$'\t'/\\011}
    MOUNT_PATH="$path" awk '$5 == ENVIRON["MOUNT_PATH"] {print $1}' /proc/self/mountinfo
}

connect_share() {
    local i=$1 dest=${targets[$1]} src=${sources[$1]} id entry
    protected_path "${dest%/*}" || { echo "Missing or unsafe parent of $dest" >&2; return 1; }
    id=$(mount_id "$dest") || return 1
    if [[ -n $id ]]; then
        if [[ $id != "${owned[i]:-}" ]]; then
            echo "Leaving existing mount alone: $dest" >&2
        fi
        return 0
    fi
    unset 'owned[i]'
    if [[ ! -e $dest && ! -L $dest ]]; then
        mkdir -m 0755 -- "$dest" || return 1
    fi
    if ! protected_path "$dest" ||
        ! entry=$(find "$dest" -mindepth 1 -maxdepth 1 -print -quit) || [[ -n $entry ]]; then
        echo "Refusing unsafe or nonempty directory: $dest" >&2
        return 1
    fi
    echo "Mounting $src at $dest"
    timeout -k 5 "$MOUNT_TIMEOUT" mount -t cifs -o "${options[i]},uid=$USER_ID,gid=$GROUP_ID" -- "$src" "$dest" </dev/null || return 1
    id=$(mount_id "$dest") || return 1
    [[ $id =~ ^[0-9]+$ ]] || return 1
    owned[i]=$id
}

cleanup() {
    local i dest id failed=0
    for i in "${!owned[@]}"; do
        dest=${targets[i]}
        id=$(mount_id "$dest") || { failed=1; continue; }
        [[ $id == "${owned[i]}" ]] || continue
        echo "Unmounting $dest"
        timeout -k 5 "$MOUNT_TIMEOUT" umount -- "$dest" || failed=1
    done
    return "$failed"
}

main() {
    source "$config"
    local n
    for n in "${REFRESH_INTERVAL:-}" "${MOUNT_TIMEOUT:-}"; do
        [[ $n =~ ^[1-9][0-9]{0,5}$ ]] || die "Intervals must be positive integer seconds"
    done
    [[ ${USER_ID:-} =~ ^[0-9]+$ && ${GROUP_ID:-} =~ ^[0-9]+$ ]] || die "Expected numeric UID and GID"
    if [[ ${1:-} == --check ]]; then
        echo "Configured shares: ${#targets[@]}"
        return
    fi
    if (( ! ${#targets[@]} )); then echo "No shares configured"; return; fi

    local stopping=0 sleeper="" i
    trap 'stopping=1; if [[ -n $sleeper ]]; then kill "$sleeper" 2>/dev/null || true; fi' TERM INT
    while (( ! stopping )); do
        for i in "${!targets[@]}"; do
            (( ! stopping )) || break
            connect_share "$i" || echo "Will retry ${targets[i]}" >&2
        done
        (( ! stopping )) || break
        sleep "$REFRESH_INTERVAL" &
        sleeper=$!
        wait "$sleeper" || true
        sleeper=""
    done
    cleanup
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
