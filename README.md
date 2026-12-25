# Bring remote SMB shares into one local folder tree

**mounter** keeps SMB shares from multiple servers mounted at paths you
choose on a Linux host. Use those paths locally or expose them through an
existing Samba share. If a NAS starts late, mounter retries missing mounts
without waiting for a reboot.

For example, clients browsing a single Samba share backed by `/srv/media`
could see the following folders.

```text
/srv/media
├── Family Photos    ← //nas.home/Family Photos  (read-only)
├── Archive          ← //backup.home/Archive     (read-write)
└── Local            ← local storage
```

Each entry has its own credentials file and access mode. The service
leaves existing mounts alone and tries to unmount its own on a clean stop.
It never edits smb.conf.

## Quick start

CIFS mounts use `iocharset=utf8`. The running kernel needs built-in UTF-8
support or the `nls_utf8` module. On Ubuntu the installer can install the
[matching kernel modules package](INSTALLATION.md#kernel-utf-8-support).

From a trusted checkout on Debian or Ubuntu with systemd, run:

```bash
bash tests/smoke.sh
sudo ./install.sh
```

The first install enables the service with an empty list. It exits cleanly
until you [configure credentials and mount points](INSTALLATION.md).
See [Design notes](DESCRIPTION.md) for retry behavior and shutdown limits.

## License

mounter is licensed under the [GNU General Public License version 3](LICENSE)
(`GPL-3.0-only`).
