# Security model

WA History is an independent, local notification archive. Use it for accounts you control and follow your organisation’s policies. Review the source before installing on a work Mac. This software has not had an independent security audit.

## Access

The LaunchAgent runs under the logged-in account. The reader targets the macOS notification store, never WhatsApp chat files. The normal notification permission covers delivery by one app. It cannot list another app’s notifications.

The reader accepts only the db2 path in the system folder picker. It saves an app-scoped, read-only bookmark as db2.bookmark in the private, backup-excluded support directory with owner-only permissions. Treat this as confidential. Do not copy it to another device or include it in a release. On startup the reader resolves the bookmark without UI or mounting drives, checks the path again and renews stale bookmarks. It keeps the scope active while monitoring. To revoke the saved authorization, stop the reader and remove the bookmark, or uninstall the utility. Restoring a grant depends on macOS and the app’s signing identity.

Before monitoring, the reader applies additional process restrictions and exits if installation of those restrictions fails. It allows reads from the database and its WAL and shared-memory files, its own app bundle for code-signature checks, required system resources and its archive folder. It denies source writes. It uses SQLite read-only mode, query-only mode, no symlink following and in-memory temporary storage. It checks the app list, then examines candidate records including Safari and iPhone relay data in memory to determine the source. Matching can change across OS versions.

The installed reader and viewer use a legacy macOS sandbox facility. The profiles block direct socket networking and process creation. These are additional protections, not the App Store App Sandbox or a complete defence against compromised code. The apps use system services such as authentication, file browsing and System Settings. The viewer and reader have no telemetry, web server, cloud sync or account requirement. A broad macOS privacy grant has risks beyond these code restrictions. Avoid Full Disk Access where possible. Never grant it to the viewer or your terminal for this project.

## Storage

Apple CryptoKit provides P-256 key agreement, HKDF-SHA256 and AES-256-GCM. Each reader process generates a fresh ephemeral key. A build from source pins the device public key in its own bundle. The portable build checks the public key against the persisted Secure Enclave reference at startup before applying monitoring restrictions. This check cannot defend against a malicious local process replacing both files. Each record has its own nonce. The encrypted payload includes the displayed name, message text, source and optional notification identifier. Delivery time is authenticated but visible to allow expiry. Counts, sizes, deduplication hashes, timestamps, status and retention remain visible. This is field encryption, not whole-database encryption.

The viewer requests device owner authentication. Using the Secure Enclave key requires user presence. Its device-bound reference is stored in the private app support directory. Losing that reference, the device or access to its Secure Enclave can make the history permanently unreadable. There is no password reset or remote recovery. The app excludes its storage folder from backup. The viewer locks on deactivation, sleep, hide, minimise, 60 seconds of inactivity or 15 minutes per session. Plaintext exists in memory while capturing and viewing. The app cannot prevent screenshots, screen observation, other backup software, malicious local processes or deletion of files by the account owner.

For private vulnerability reports, use the repository’s private security reporting feature if enabled. Never post real previews, database files, key references or unredacted logs in a public issue.

The installer runs separately. It copies the bundled apps, prepares per-user key material and Safari web-app identifiers, and uses the system launchctl tool to register the reader. It does not contact an update server. It does not grant itself macOS permissions. Ad hoc signatures verify local integrity only. Public releases need a verified publisher.

## Optional update checks

Only the separate WA History Updates helper contacts GitHub, on explicit request or after opt-in. It uses the macOS App Sandbox with outgoing networking and no shared containers or file-access entitlements. The viewer passes a fixed check mode. The request targets a fixed HTTPS Atom feed with no cookies, saved credentials, device ID, installed version or archive data. GitHub can see ordinary connection metadata such as the public IP. The helper blocks redirects, limits response size, ignores release text, accepts numeric version links for this repository and opens the public release page only after a click. This is a notification mechanism. It cannot verify the identity of a downloaded application. Always verify the publisher before installing.
