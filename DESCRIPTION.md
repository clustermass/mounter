# Design notes

- A single root process checks Linux mount IDs in /proc/self/mountinfo.
  It mounts missing entries sequentially and sleeps after each pass.
  A slow server can delay later entries. Each mount or unmount has a
  timeout plus a five-second kill grace period. Kernel I/O can still block.
- An existing mount is skipped even if it points to another server.
  The kernel CIFS client handles connection recovery for mounted shares.
  An entry in the mount table does not prove the NAS is responding.
- On SIGTERM the service finishes the current attempt and checks the
  IDs it recorded before requesting normal unmounts. Busy mounts remain.
  IDs are held in memory. A crash or forced stop can leave mounts that
  the next process treats as external. Review them with findmnt.
  Increase TimeoutStopSec for many slow mounts.
- Keep one manager per path. Concurrent mount operations by another
  administrator can race the checks. Avoid overlapping fstab or automount
  rules. The service runs in the host mount namespace so Samba sees mounts.
- A single local UID/GID applies to all shares. The default options
  include nosuid, nodev and noexec. Only SMB/CIFS shares are supported.
- For simple fixed mounts, systemd automount units or fstab may suffice.
  This service is useful for proactive retries and a shared configuration
  across several servers.
- DESTDIR=/absolute/staging/path ./install.sh stages files without package
  or service changes. The smoke test simulates mount commands and failures.
