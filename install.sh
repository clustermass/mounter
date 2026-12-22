#!/bin/bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
root=${DESTDIR:-}
lib=$root/usr/local/lib/mounter
etc=$root/etc/mounter
if [[ -z $root ]]; then
    (( EUID == 0 )) || { echo "Run sudo ./install.sh" >&2; exit 1; }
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
