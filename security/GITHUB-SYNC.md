# Manual GitHub sync with a signed update

The carousel entry checks the latest stable version in the one fixed public repo
ruvezove/yasb-widgets. The existing v0.1.0 Release is unsigned and cannot be
staged or applied. Checking a version does not trust any asset. No request is
made until the user presses a button; YASB is not restarted by the helper.

To enroll after a separately trusted production key is provided, use a
user-controlled directory named .config/ruvez-yasb-update next to the installed
.config/yasb profile. Add public-key.json, inventory.json and sequence exactly as
documented in security/APPLY.md. Set python-path.txt to the absolute path of a
trusted local Python 3 executable (python.exe). Use an existing non-admin host
installation. Never copy a key or allowlist from a release, or enroll a fixture
key. These settings are not present in this candidate.

A release publisher supplies exactly yasb-update.json, yasb-update.sig and
yasb-update.zip using the previous offline manifest scheme. The tags and URLs
must be from the fixed GitHub repository and the manifest sequence must increase.
Click Download and verify to stage; the status is advisory until signature and
per-file hashes are actually accepted. After successful verification, the popup
provides a separate fixed PowerShell invocation for that sequence. Close YASB,
then copy and execute the command. It verifies everything again, refuses a
running YASB or incompatible/downgraded release, saves originals, and recovers a
partially applied transaction with -Mode recover. Startup is manual after success.
Only pre-existing explicitly allowlisted QML and JS can be changed; no EXEs,
PowerShell, bootstrap code, user config, notes, contact or pairing data.

The Qt UI may use a PowerShell launcher already available on Windows; the
launcher requires the locally chosen Python absolute path and no downloaded
code is executed. This package stages the flow only: neither production keys
nor an updated GitHub release are installed or published with this candidate.
 
## Existing Setup v0.1.0

The regular Setup is add-only and correctly refuses to overwrite a modified
navigation package. For the exact original v0.1.0 Setup, use the separate
reviewed offline Sync bootstrap. Verify its patch ZIP checksum from a trusted
independent channel. Extract it outside the YASB profile, close YASB, run
python security/bootstrap_sync_v010.py to preview, then repeat with --apply.
This is not an unsigned automatic update; it is a user-reviewed manual one-time
bootstrap. It only replaces the exact old WidgetUpdates.qml, installs four
known companion files that must not already exist, and retains the old file.
On ordinary copy/lock failure it reverses the replacements. A local modification
or prior install fails closed. Do not overwrite a customized copy; compare it
manually. If Windows stops in the middle, the retained backup/scratch directory
is available for manual recovery before reopening YASB. Enrollment of the
trusted key is still required afterward.

For release signing, the owner generates and keeps the RSA private key only on
their trusted device or hardware-backed keystore. Agents receive neither the
private key nor a token. Sign the exact manifest bytes offline with SHA-256
RSA PKCS#1 v1.5. Publish the ZIP, manifest and raw signature. Install only the
public-key.json in the local trust directory and verify its fingerprint using
a second trusted channel. Pin approved QML/JS inventory and starting sequence
once; no GitHub metadata or unsigned v0.1.0 can replace that trust.
