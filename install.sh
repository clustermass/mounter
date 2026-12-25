#!/bin/bash
set -euo pipefail
ensure_nls_utf8() {
    local kernel=$1 config=$2 os_release=$3
    local package="linux-modules-extra-$kernel" ID=
    if [[ -r $config ]] && grep -qx 'CONFIG_NLS_UTF8=y' "$config"; then
        return 0
    fi
    # modprobe also succeeds for loaded modules and built-ins known to kmod.
    if ! command -v modprobe >/dev/null; then
        echo "Cannot check nls_utf8 for $kernel. Install kmod or verify CONFIG_NLS_UTF8=y in $config." >&2
        return 1
    fi
    modprobe nls_utf8 2>/dev/null && return 0

    if [[ -r $os_release ]]; then
        source "$os_release"
    fi
    if [[ $ID == ubuntu ]] && command -v apt-get >/dev/null &&
        command -v apt-cache >/dev/null && ! modinfo nls_utf8 &>/dev/null; then
        if apt-get update && LC_ALL=C apt-cache policy "$package" |
            awk '$1 == "Candidate:" && NF >= 2 && $2 != "(none)" { found=1 } END { exit !found }'; then
            apt-get install -y "$package" && modprobe nls_utf8 && return 0
        else
            echo "No confirmed APT candidate for $package. Check your repositories." >&2
        fi
    fi
    echo "CIFS iocharset=utf8 requires kernel UTF-8 support. Cannot load nls_utf8 for $kernel." >&2
    echo "Check modprobe (kmod), install matching kernel modules or use CONFIG_NLS_UTF8=y, then retry." >&2
    return 1
}

if [[ ${BASH_SOURCE[0]} != "$0" ]]; then return 0; fi
cd -- "$(dirname -- "$0")"
root=${DESTDIR:-}
lib=$root/usr/local/lib/mounter
etc=$root/etc/mounter
if [[ -z $root ]]; then
    (( EUID == 0 )) || { echo "Run sudo ./install.sh" >&2; exit 1; }
    kernel=$(uname -r)
    ensure_nls_utf8 "$kernel" "/boot/config-$kernel" /etc/os-release
    if ! command -v mount.cifs >/dev/null; then
        if command -v apt-get >/dev/null; then
            apt-get update
            apt-get install -y cifs-utils
        else
            echo "Install cifs-utils first" >&2
            exit 1
        fi
    fi
    for cmd in systemctl mount umount timeout awk realpath find stat; do
        command -v "$cmd" >/dev/null || { echo "Missing $cmd" >&2; exit 1; }
    done
fi
install -d -m 0755 "$lib"
install -d -m 0700 "$etc" "$etc/credentials.d"
if [[ ! -e $etc/shares_list.cfg ]]; then
    install -m 0600 shares_list.example.cfg "$etc/shares_list.cfg"
fi
bash -n "$etc/shares_list.cfg"
if [[ -z $root ]]; then ./mounter.sh --check; fi
install -m 0755 mounter.sh "$lib/"
install -m 0600 credentials.example shares_list.example.cfg "$etc/"
install -Dm 0644 mounter.service "$root/etc/systemd/system/mounter.service"
if [[ -z $root ]]; then
    systemctl daemon-reload
    systemctl enable mounter.service
    systemctl restart mounter.service
    echo "Edit $etc/shares_list.cfg and restart mounter after adding shares."
fi
