#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source ./install.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
log=$tmp/log
modprobe() {
    echo "modprobe $*" >> "$log"
    [[ $state == available || ( $state == missing && -f $tmp/installed ) ]]
}
modinfo() { [[ $state == blocked ]]; }
apt-get() {
    echo "apt-get $*" >> "$log"
    if [[ $1 == install && $state == missing ]]; then touch "$tmp/installed"; fi
}
apt-cache() {
    echo "apt-cache $*" >> "$log"
    echo "  Candidate: $candidate"
}
apt() { echo apt >> "$log"; }
export -f apt apt-get apt-cache modprobe modinfo
export log
: > "$log"
DESTDIR=$tmp/stage ./install.sh
[[ ! -s $log ]]

check_case() {
    local state=$1 candidate=$2 expected=$3 calls=$4 result=0
    : > "$log"
    ensure_nls_utf8 test "$tmp/config" "$tmp/os" 2>"$tmp/error" || result=$?
    [[ $result == "$expected" && $(cat "$log") == "$calls" ]]
    if (( result )); then grep -q 'Cannot load nls_utf8 for test' "$tmp/error"; fi
}
echo ID=ubuntu > "$tmp/os"
echo CONFIG_NLS_UTF8=y > "$tmp/config"
check_case builtin none 0 ""
echo CONFIG_NLS_UTF8=m > "$tmp/config"
probe="modprobe nls_utf8"
query="$probe
apt-get update
apt-cache policy linux-modules-extra-test"
install_calls="$query
apt-get install -y linux-modules-extra-test
$probe"
check_case available none 0 "$probe"
check_case blocked 1 1 "$probe"
check_case missing '(none)' 1 "$query"
check_case unloadable 1 1 "$install_calls"
check_case missing 1 0 "$install_calls"
echo ID=debian > "$tmp/os"
check_case unloadable 1 1 "$probe"
echo "Kernel UTF-8 dependency tests passed"
