# One-click signed YASB installs (review candidate)

Check GitHub to see the available tag. **Скачать и установить** is the explicit
authorization for that release. YASB validates signature, repository, sequence
and local inventory first, shows the verified tag and replacement/addition
counts, and gives a short Cancel window. Only then does the trusted local
Python helper start a detached worker. If process isolation or the app identity
check is unavailable, the helper does not stop YASB.

The existing YASB is shut down through its own CLI, never forced. The worker
writes journaled backups, applies approved QML/JS, verifies each written file,
and starts the same official executable. If a new bar startup fails, it
attempts graceful shutdown, restores exact backup files if safe, and restores
the old bar. Signed sequence is never reduced. The installed outcome is
recorded locally in the updater trust directory. An incomplete journal or
abandoned handoff remains fail-closed: do not delete active-install.json by
hand while any worker may still run.

New widgets are OFF unless their exact IDs and file sets are approved in
both local inventory.json and new-widgets.json. Example review-only policy:

    {"ruvez.example":["Example.qml","manifest.json"]}

Enroll the exact file names in inventory.json as widgets/ruvez.example/...
separately. New content is limited to a fresh ruvez.* directory with a
matching manifest, a QML entry point and optionally reviewed QML/JS files.
Conflicting directories and stock/third-party namespaces are refused. No new
EXEs, PowerShell, layout settings, arbitrary JSON, config.yaml edits, or
automatic activation in the bar. To display a newly installed widget in a
specific bar, select it in your own config. Use the audited standalone Setup
for native helpers or config changes.

Existing v0.1.1 stays unchanged. The next release batch should use sequence 2
(or a newer reviewed sequence) and the same signing protocol. The current
v0.1.1 or local direct-Python bootstrap lacks this worker, so once approved an
explicit one-time bootstrap or a new verified full Setup is required. No
unsigned auto-update path is added, and no synthetic key is enrolled.
