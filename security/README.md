# Signed release verifier (offline, fail closed)

Python 3.11+ standard library. This directory deliberately ships **no production key**,
signatures, updater bootstrap, network client, or setup execution script. The
fixed repository identity is `ruvezove/yasb-widgets`. Never accept the trust key,
inventory, or version floor from a release archive, remote metadata, redirect, or
app state that the downloaded release can modify.

Wire format: UTF-8 JSON with exactly `schema` (integer 1), `repository`
(fixed above), `sequence` (strictly increasing positive integer),
`archiveSha256` (lowercase hex), and `files` mapping each exact archive
entry path to `size` (bytes) and `sha256` (lowercase hex). The detached signature
is raw RSA PKCS#1 v1.5 / SHA-256 over the manifest's exact bytes. Pinned public
key JSON has exact `n` lowercase hexadecimal and integer `e` 65537; key sizes
2048/3072/4096. Fixture signing generates private keys in process memory only.
Inventory is a local, preapproved JSON array of permitted archive entries.
Whole-archive hash and per-entry digests must match. No directory entries.
The checker rejects same/older sequence instead of treating it as an upgrade.

Use `verify_release.py --manifest FILE --signature FILE --public-key TRUSTED_FILE
--inventory TRUSTED_FILE --zip FILE --installed-sequence N`. The checker returns
a preview plan; it changes nothing. A later installer must reverify staged bytes,
not trust a previously printed plan alone. Use a user-owned fixed installation
root, guard every destination against filesystem races/reparse points, update
only managed files, preserve profiles, and commit/roll back version and files
together. Same-account arbitrary code can rewrite user-owned trust or rollback
state and is out of scope. No network action should run without an approved
production trust anchor. Rotation requires separately authenticated trust
metadata, not a key shipped by the newly downloaded release.

Run `python test_verify_release.py` on Windows with PowerShell 7 for ephemeral
test signing only.
