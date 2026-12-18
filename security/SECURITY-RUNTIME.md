# Additional internal audit notes

The adjacent locally installed SyncHost.exe is part of the verified Setup or
explicitly reviewed bootstrap; it is not a release-update asset or a downloaded
program. The QML never reads an executable path out of settings. SyncHost checks
Windows ownership and writable principals, rejects reparse points and unexpected
local paths, checks an explicitly approved python.exe SHA-256, holds the file
read-only without rename/write sharing while launching it, and runs only the
installed SignedChannel.py or InstallChannel.py. The later program verifies the
same runtime pin and local trust scope again. This cannot defend against admins,
the owner, or already-running malware under the same Windows user.

For a new profile manually pin your trusted python.exe with Get-FileHash
-Algorithm SHA256, using lowercase SHA-256 hex in python-sha256.txt next to
python-path.txt in the trust folder. That folder must be controlled by the
current user; the updater refuses shared writable folders rather than changing
ACLs. If your trusted Python upgrades, explicitly verify and renew the hash.
Do not copy a runtime path or pin from a remote Release. The reviewed personal
bootstrap verifies and copies the existing confirmed runtime pin into its new
separate hash file, without changing the signed sequence or Windows policy.

Immediately before handoff, and again before stop, GitHub latest must still
report the same published tag with its three exact staged asset hashes and
sizes. Loss, rate limit or timeout does not stop YASB. The short poll of the
local receipt reads no network data. A startup rollback retains the highest
verified sequence, reports "rolled back" and requires a higher signed sequence;
the same cached package can never reinstall or be reported as active by mistake.
