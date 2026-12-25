# Install and configure mounter

## Prepare the server

Use Linux with systemd, Bash 4.4+, GNU coreutils, util-linux, findutils,
awk and cifs-utils. The installer uses apt-get if mount.cifs is missing.
On other distributions install cifs-utils first.

If replacing an old mounter.service, back up its unit and settings first.
Review the old unmount_all.sh and current mounts before stopping it.
The old stop script tries to unmount every configured path. Ensure no
clients are using them. Stop the old service before installing.

```bash
git clone <repository-url> mounter
cd mounter
bash tests/smoke.sh
sudo ./install.sh
```

The installer copies the script to /usr/local/lib/mounter, installs the
unit, enables boot startup and restarts the service. An empty configuration
results in an inactive service with a successful exit.

### Kernel UTF-8 support

CIFS with `iocharset=utf8` requires `CONFIG_NLS_UTF8=y` (built in) or the
`nls_utf8` module. The installer checks the running kernel configuration
in `/boot` and uses `modprobe` from kmod if built-in support is unconfirmed.
On Ubuntu, if the module is missing, it refreshes APT metadata and installs
`linux-modules-extra-$(uname -r)` when APT offers a candidate. It then
retries loading the module. Failure stops installation before the service
is restarted. Staged installs with `DESTDIR` skip these system checks.

If mounting fails with error 79 and the kernel reports
`iocharset utf8 not found`, check the running kernel and package availability
on Ubuntu.

```bash
grep '^CONFIG_NLS_UTF8=' "/boot/config-$(uname -r)"
apt-cache policy "linux-modules-extra-$(uname -r)"
```

For modular support (`=m`) with a missing module and an available package,
run the following on Ubuntu.

```bash
sudo apt install "linux-modules-extra-$(uname -r)"
sudo modprobe nls_utf8
```

If no matching package is available, check the configured repositories
or boot a kernel with UTF-8 support and rerun the installer.

## Add a remote server

Create a separate file per remote account. Use a simple filename such as
nas or backup. Run the install command only for a new file.

```bash
sudo install -m 600 /etc/mounter/credentials.example /etc/mounter/credentials.d/nas
sudoedit /etc/mounter/credentials.d/nas
```

Replace the placeholders with the actual values, one per line, without
shell quotes. Add a domain line only when required.

```ini
username=media-reader
password=replace-me
domain=WORKGROUP
```

Credentials stay in plaintext on the server. Keep them root-owned with
mode 0600 inside the private credentials.d directory. Never commit them.

## Choose local paths

Use a dedicated parent such as /srv/media. For an existing Samba share,
check its permissions before choosing a path. All parent directories must
be root-owned without group or other write access. Use writable subfolders
for local uploads. Leave the mount point empty or let mounter create it.
Avoid symlinks and nested mounts.

```bash
sudo mkdir -p /srv/media
id -u media
id -g media
sudoedit /etc/mounter/shares_list.cfg
```

Replace media with the local account that needs access. Set USER_ID and
GROUP_ID to the numeric results. Use one line per share. The second example
requires a second credentials file named backup.

```bash
REFRESH_INTERVAL=30
MOUNT_TIMEOUT=20
USER_ID=1000
GROUP_ID=1000

share "//nas.home/Family Photos" "/srv/media/Family Photos" "nas" ro
share "//backup.home/Archive" "/srv/media/Archive" "backup" rw
```

Both intervals are integer seconds. Access defaults to ro. Specify rw
only where remote writes are intended. The configuration is trusted Bash
executed as root. Keep it root-owned and mode 0600.

For migration, pair each old SHARES entry with its MOUNTING_POINTS path
or the old share_N directory. Move USER_NAMES and PASSWORDS into credentials
files manually. Drop SERVICE_FOLDER. Do not copy the old config wholesale.

## Verify

```bash
sudo /usr/local/lib/mounter/mounter.sh --check
sudo systemctl restart mounter
sudo journalctl -u mounter -n 50 --no-pager
findmnt -M "/srv/media/Family Photos"
ls -la "/srv/media/Family Photos"
```

The check validates configuration and credential metadata offline. Verify
each mount separately. An active service can still be retrying failed mounts.
After editing credentials or options, restart during a quiet period.

If re-exporting via Samba, verify the view from an actual client. Remote
access uses the configured SMB account for everyone who can access the
mount. Restrict Samba access accordingly. Avoid privileged Samba users
who could write to the local directory while the NAS is offline.
Aggregating free space across servers is outside this service's scope.

## Update or remove

Run `git pull --ff-only` and `sudo ./install.sh` to update. Installed settings
and credentials are preserved. The restart briefly interrupts managed mounts.

### Troubleshooting Unicode filenames

Mounter passes `iocharset=utf8` on each new CIFS mount. Existing mounts
keep their old options. If Samba clients show short names and Linux shows
question marks, check the Linux mount first.

Close open files and disconnect clients before updating. From the updated
checkout, stop the service and check both mount points (adapt paths as needed).

```bash
sudo systemctl stop mounter
findmnt -M /media/share/Synology_Files
findmnt -M /media/share/Synology_Photo
```

If either mount remains, check its source and resolve any busy or unmanaged
mount before continuing. Once both are unmounted, run the installer, which
restarts the service, and verify the new mounts.

```bash
sudo ./install.sh
systemctl is-active mounter
for path in /media/share/Synology_{Files,Photo}; do
    findmnt -M "$path" -t cifs -o SOURCE,TARGET && LC_ALL=C.UTF-8 ls -1 -- "$path"
done
LC_ALL=C.UTF-8 ls -A -- /media/share/Synology_Files/Документы
```

Compare with the names on the NAS. Open a known folder on each share
locally and through Samba from Windows. If names are still wrong locally,
compare with a separate read-only CIFS mount and review kernel CIFS logs
before changing Samba settings.

### Removal

To remove, close open files, then run:

```bash
sudo systemctl disable --now mounter
findmnt -t cifs
```

Review any remaining mounts before proceeding. For a busy mount, close
users of that path and run `sudo umount /path/to/mount` after confirming
its source. Then remove the program and unit:

```bash
sudo rm /etc/systemd/system/mounter.service /usr/local/lib/mounter/mounter.sh
sudo systemctl daemon-reload
sudo rmdir /usr/local/lib/mounter
```

The mount directories and /etc/mounter remain. Securely retire credentials
when they are no longer needed.
