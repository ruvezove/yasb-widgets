# YASB signing key: owner instructions

The installed key is a named current-user RSA-3072 signing key in Windows CNG
(Microsoft Software Key Storage Provider). No certificate or Windows trust
setting is changed. No private key has been exported or written to a file.
The key can sign while code runs as the current Windows user: keep that
account and device protected. A non-exportable key cannot be copied to
another PC or recovered from this kit. Keep the public fingerprint in an
independent record. If the Windows profile or key is lost, use a new,
explicitly reviewed bootstrap and a replacement public fingerprint; never
silently trust a key from a GitHub release. Do not reset a trusted sequence
floor until the rotation procedure is explicitly reviewed.

## First signed baseline

The signature covers exactly the reviewed, single-file sequence-1 baseline.
Its WidgetUpdates.qml is identical to the one in the manual v0.1.0 bootstrap,
so after successful bootstrap, applying this baseline can legitimately report
zero file changes. The current production key already signed this baseline;
generating another key is neither necessary nor desirable.

To repeat the same signature in the *same Windows account*, launch PowerShell 7
inside this kit and run:

    pwsh -NoProfile -File .\Sign-FirstRelease.ps1 -Output "$env:LOCALAPPDATA\RuveYasbSigning\recheck-v1"

On the current PC the same named key is reopened. Use this command only after
verifying the kit and choosing a new output directory. No password is sent to
anyone and no private-key file is created. On a different Windows account this
command would generate a *different* key; do not do that for this release.

Public key fingerprint (SHA-256 of exact public-key.json bytes):

    6ff9e1ecf3ece6fe7264d8e0c1ae72c16b9cdcdb3dae2ccaabb9dfdeac6355e2

Verify the three signed-release files using the existing local verifier, with
a separately checked public key and local inventory. Then publish exactly
yasb-update.json, yasb-update.sig, yasb-update.zip as assets of non-draft stable
release v0.1.1 after the reviewed updater source commit is visible. Do not
overwrite v0.1.0 and do not trust the GitHub page as the only origin of public
key material. The existing Setup ZIP and this source kit are separate; they
are not signed update assets.

## Local trust enrollment (deliberate and separate)

1. Install the reviewed Sync bootstrap manually or use a future reviewed Setup
   with Sync included. Keep the old window copy for recovery.
2. Confirm the public key fingerprint via a second trusted channel. Place
   public-key.json, approved inventory.json, a sequence text file containing
   0 (new enrollment only), and python-path.txt containing the absolute path
   to an existing trusted python.exe in your local
   %USERPROFILE%\.config\ruvez-yasb-update directory. Do not copy a private key.
   Do not overwrite this directory or reduce its sequence if it already exists.
3. Verify the public key digest yourself:

       Get-FileHash -Algorithm SHA256 .\public-key.json

4. Check GitHub in the carousel. After the new release is published, use
   Download and verify, then manually close YASB and run the command the UI
   shows. This first baseline enrolls sequence 1; no executable, script, or
   personal setting can be delivered by the signed channel.
