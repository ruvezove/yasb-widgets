# v0.1.2 candidate, not published or signed

The existing-widget pilot sequence 2 changes only WeatherLabels.js. It is a
byte-identical original module on the old public Setup and the personal profile.
Missing/boolean/whitespace weather codes no longer look like clear skies; icon
fallback understands day and night suffixes. The pilot carries no worker, QML
loader, scripts, binary, or config and works with v0.1.1's manual updater.
No fixture/dummy widget is published. The existing v0.1.1 release stays intact.

For new Windows 11 x64 users, install the reviewed Setup and official YASB v3 Dev
(tested base 1e1a221c). Python 3.15 is tested. Explicit local enrollment of trusted
public key, exact inventory and strictly local absolute Python path is necessary
for updates. Pin the trusted absolute Python executable and its reviewed SHA-256 in
python-path.txt and python-sha256.txt under local .config/ruvez-yasb-update.
The app uses a fixed local SyncHost installed by the verified Setup, not a
locally mutable interpreter launch setting. See SECURITY-RUNTIME.md.

The updater rejects broad write ACLs, linked files, bad origin, bad signatures,
stale sequences, unexpected package paths and scope. Settings/permissions aren't
modified. Third-party Python provenance remains the owner's responsibility.

Existing working direct-Python setup: manually review and preview
bootstrap_oneclick.py (run without arguments) using trusted Python. With YASB
closed, run it with --apply after explicit approval. Only the six runtime code
paths are changed; backups remain; keep signed sequence and config. Start YASB
once. Other profiles use the proper earlier bootstrap or clean full Setup.
For a startup failure restore the documented backup at unchanged sequence.

Unknown/offline, expired reachability, rate limit and timeouts keep installation
disabled. Use Check GitHub once connection has returned. A failed download stops
before the handoff and never closes YASB. The explicit installation click shows
tag and count, then a cancellable handoff. If graceful stop fails, no writes.
Installing a new widget does not enable it in the status bar; its exact
ruvez.* ID and file set must first be enrolled locally and its configuration
activated by the user. No native binaries/scripts/config through signed updates.

After independent audits and approved commit, sign the inspected Setup archive
and its full manifest and sign the reviewed pilot manifest using the existing
owner-held key. Publish stable v0.1.2 with exact yasb-update.json, yasb-update.sig,
yasb-update.zip; optional Setup, signatures and migration as distinct assets.
These are not generated production signatures or GitHub publication.
