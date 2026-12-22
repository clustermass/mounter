#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export DESTDIR=$tmp
./install.sh
cfg=$tmp/etc/mounter/shares_list.cfg
echo '# retained' >> "$cfg"
./install.sh
grep -q retained "$cfg"
source "$tmp/usr/local/lib/mounter/mounter.sh"
config=$cfg
main --check
[[ $(mount_id /) =~ ^[0-9]+$ ]]
credentials=$tmp/etc/mounter/credentials.d
cp "$tmp/etc/mounter/credentials.example" "$credentials/nas"
stat() {
    if [[ $2 == %u:%a ]]; then echo "0:$(command stat -c %a -- "${@: -1}")"
    else echo '0 755'; fi
}
dest="$tmp/Family Photos"
share "//nas/My Photos" "$dest" nas ro
if (share //nas/Other "$dest" nas); then exit 1; fi
chmod 644 "$credentials/nas"
if (share //nas/Other "$tmp/other" nas); then exit 1; fi
chmod 600 "$credentials/nas"
# No real mount or umount can run in this test.
mount_id() { cat "$tmp/id"; }
timeout() {
    shift 3
    printf '%s\n' "$@" >> "$tmp/actions"
    case $1 in
        mount) [[ -f $tmp/online ]] || return 1; echo 123 > "$tmp/id" ;;
        umount) : > "$tmp/id" ;;
        *) return 1 ;;
    esac
}
: > "$tmp/id"
if connect_share 0; then exit 1; fi
touch "$tmp/online"
connect_share 0
connect_share 0
[[ $(grep -cx mount "$tmp/actions") == 2 ]]
grep -Fxq "$dest" "$tmp/actions"
grep -Fxq '//nas/My Photos' "$tmp/actions"
grep -q 'credentials=.*nas,ro,' "$tmp/actions"
if grep -q password "$tmp/actions"; then exit 1; fi
echo 456 > "$tmp/id"
cleanup
[[ $(cat "$tmp/id") == 456 ]]
: > "$tmp/id"
connect_share 0
cleanup
[[ ! -s $tmp/id && -d $dest ]]
touch "$dest/local"
if connect_share 0; then exit 1; fi
echo "Smoke tests passed"
