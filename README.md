<p align="center">
  <img src="./AppIcon.png" width="112" alt="WA History app icon">
</p>

<h1 align="center">WA History</h1>
<p align="center"><strong>Search the WhatsApp previews your Mac has already received.</strong></p>
<p align="center">
  <a href="https://github.com/Kumaresh-Kulothungan/WAHistory/releases/tag/v2.1.0">📦 Download v2.1.0 preview</a> ·
  <a href="#homebrew">🍺 Homebrew</a> ·
  <a href="#setup">Setup</a> ·
  <a href="./SECURITY.md">Privacy &amp; security</a> ·
  <a href="./LICENSE">MIT license</a>
</p>

Cleared a notification before you finished reading it? WA History saves incoming WhatsApp previews in a searchable archive on your Mac. Once saved, a preview can stay in your history even if the sender deletes the message.

## ✨ What you get

| | |
| --- | --- |
| 💬 **Chats** | Find a name or phrase and browse previews in conversation order. |
| 🔎 **Sources** | Filter WhatsApp, Business and Safari. Mirrored iPhone notifications work when macOS identifies the source. |
| 🟠 **Deletion notices** | See the original preview highlighted when a matching deletion notice arrives. |
| 🔐 **Local privacy** | Names and text are encrypted. Unlock with Touch ID or your Mac password. No cloud sync, analytics or subscription. |
| 🎨 **Appearance** | Choose from three palettes, four wallpapers and four bubble styles. Preview your changes with sample text. |
| 🗓️ **Retention** | Keep 30 days by default, change the limit or pause capture. The reader can start at login with its menu bar icon hidden. |

> [!IMPORTANT]
> WA History can only save text that macOS delivers and the reader sees in time. It cannot recover a message that disappeared before capture. Clearing a notification never counts as proof of deletion.

<a id="setup"></a>
## 🚀 Get started

**Requirements** · macOS 14 or newer and a Mac with Secure Enclave. The universal build includes Apple silicon and Intel. Tested on an M1 MacBook Air running macOS 27.3. Other configurations are unverified.

> [!WARNING]
> **v2.1.0 is a preview.** The installer is ad hoc signed and has not been notarized by Apple. Gatekeeper may block it. Keep macOS protections enabled and use the source build if needed.

<a id="homebrew"></a>
### 🍺 Install with Homebrew

### Prebuilt installer

```sh
brew install --cask kumaresh-kulothungan/wahistory/wa-history-installer
open -a "Install WA History"
```

Homebrew places the **installer** in Applications. Open it to finish setup. The preview is ad hoc signed. If Gatekeeper blocks it, keep protections enabled and build from source. To update, run `brew upgrade --cask wa-history-installer` and reopen the installer. Removing the cask removes the installer only.

### Build locally with Homebrew

The [Homebrew tap](https://github.com/Kumaresh-Kulothungan/homebrew-wahistory) downloads the verified source ZIP. Setup builds the app on your Mac using Apple Command Line Tools with the macOS 26 SDK or newer.

```sh
brew install kumaresh-kulothungan/wahistory/wa-history
wa-history install
```

Continue with the folder approval in step 2 below. Launch with `wa-history` and check the reader with `wa-history status`. To upgrade, run `brew update`, `brew upgrade wa-history` and then `wa-history update`. For a complete uninstall, run `wa-history uninstall` before `brew uninstall wa-history`. The first command asks before permanently removing the local archive.

### 📦 Install from the release

1. **Choose a build.** Open the [release downloads](https://github.com/Kumaresh-Kulothungan/WAHistory/releases/tag/v2.1.0). For a local build, extract **WAHistory-source.zip**, review the files and open **Install.command**. This requires Apple’s Command Line Tools with the macOS 26 SDK or newer. For the prebuilt preview, extract **WAHistory-macOS.zip** and open **Install WA History**.
2. **Approve one folder.** Select **Choose folder…** or **Install & choose folder…**. Check that macOS shows `~/Library/Group Containers/group.com.apple.usernoted/db2` and click **Allow and remember**. Leave Full Disk Access off.
3. **Check capture.** Open **WA History** from Spotlight. Look for **Listening** or **Checking periodically**. Have someone send a harmless test message while the chat is in the background.

The reader saves a read-only bookmark and restores it silently at login. If access is revoked or the folder or app identity changes, use **Choose folder…** on the lock screen.

<details>
<summary>Cloning the repo or using GitHub’s automatic source download?</summary>

The initial web upload does not preserve script permissions. From the project folder run

```sh
chmod +x *.command *.sh
./Install.command
```

The **WAHistory-source.zip** release asset already includes executable scripts.
</details>

## 🛡️ What the reader can see

The selected folder holds notifications from multiple apps. The reader opens the database read-only and filters for WhatsApp. It never edits Notification Centre or WhatsApp. Saved names and message text are encrypted on this Mac. Timestamps, record sizes and counts remain visible. The archive can outlive the original message, so use it only with accounts you control.

WA History depends on an undocumented macOS database that may change. It is independent of WhatsApp, Meta and Apple. Read the [security model](SECURITY.md) before installing on a work Mac.

## 🔄 Update alerts

Open **Updates…** on the lock screen or in Settings. Choose **Check GitHub Now** for a one-time check, or enable **Check automatically once a day**. Automatic checks are off by default and run only while the viewer is active. A separate sandboxed helper reads the public GitHub release feed. GitHub sees your IP address. The archive and reader stay offline.

When a newer version is available, choose **View Update**, **Remind Me Later** or **Skip This Version**. Manual checks include skipped versions. Review the GitHub release and run the new installer to keep your local history and settings. WA History never downloads or runs updates silently.

## ⌨️ Daily use

- Unlock with Touch ID or your Mac password. Search senders or messages. Profiles use notification titles and local initials. Identical titles from the same source may merge. A contact can appear separately under different sources. Contacts and profile pictures are never fetched.
- Select **Deleted** for matching notification text and linked originals. A recognized deletion phrase is a clue, not proof. An original is highlighted only when a newer notice shares its notification UUID, source and displayed name. Unlinked notices, unsupported languages and silent removals cannot establish which preview was deleted. Clearing Notification Centre alone never triggers a deletion tag.
- Press ⌘L to lock or ⌘, for Settings. Set login startup, menu bar visibility, pause capture, idle timeout and retention. The default is 30 days. Shortening retention deletes older records after confirmation. The reader prunes every five minutes while running. It imports matching records still available within retention when started or resumed.
- In **Settings → Appearance**, preview three palettes, four wallpaper choices and four bubble styles. Adjust pattern strength, corner radius, transparency and text size. Save applies your changes. Reduce Transparency in macOS overrides wallpaper and transparency.
- Open **Privacy & source code** to review the offline source. Copy the Source folder out of the app before modifying it. Rebuild with **Install.command**. The copy inside the app is part of its signature.

## 🔔 Reduce missed previews

Use **Reduce missed previews** on the lock screen. Allow WhatsApp, WhatsApp Web and web.whatsapp.com in Notifications. Check the Safari website permission, WhatsApp previews, muted chats and Focus settings. For iPhone mirroring, enable notifications from iPhone and WA Business if offered. Keep the Mac connected and check the reader status after login. Allow notifications when the display sleeps if appropriate. Prefer When Unlocked for privacy.

The reader saves only what macOS delivers and retains long enough to read. A hidden preview, notification summary, offline Mac, muted conversation or rapid deletion may leave no usable text. Some Mac and iPhone notifications are suppressed when the chat is already open. Safari and iPhone sources must expose recognizable app identifiers or origin metadata. Reinstall after adding a new Safari web app to refresh its discovered identifier. Repeat scans use a local hash. Identical deliveries on different non-Business paths within four seconds can be coalesced during a reader session.

## 🧰 Verify and remove

Open **Privacy & source code → View source code** for the bundled tools or use the extracted source. Run **Status.command** for the reader state and folder access. Run **Verify.command** and ask a contact for a harmless message while the chat is in the background. Wait for capture, confirm the text in the viewer, then dismiss only the test alert in Notification Centre. The command compares the latest delivery timestamp and the encrypted record. Other arrivals or retained dismissed rows can make the test inconclusive. Check the text again in the viewer.

Copy **Uninstall.command** outside the app, run it and type **DELETE** to remove both apps, the login agent, preferences, the local archive and the device key reference. This is irreversible. Remove any remaining permission entry for the reader in System Settings. Delete the downloaded source folder separately if no longer needed.

## 🛠️ Development

See [SECURITY.md](SECURITY.md) for the privacy model and limitations. The archive lives under `~/Library/Application Support/WA History`. Never share that directory. For development use `./test.sh`, `./TestReader.sh`, `./TestGuard.sh` and `./TestTools.sh`. Run `./TestFolder.sh` for a restricted, cross-process bookmark test. These tests use throwaway data. **Demo.swift** contains fictional conversations for visual testing and is not linked into the viewer. Run `./package.sh` to create an allowlisted ZIP and SHA-256 checksum under dist. Review the ZIP before publishing. Code is licensed under [MIT](LICENSE). See [ARTWORK.md](ARTWORK.md) for wallpaper and color palette licenses.

### Packaging

For each update, increment the three-part version in `UpdatesBuild.sh`, `build.sh` and `release.sh` together. Publish a GitHub release tagged `vMAJOR.MINOR.PATCH` with the new ZIPs and checksums. Numeric tags on preview releases also trigger alerts. Use a suffix like `-beta.1` to exclude test builds. Publishing a commit by itself does not send an update.

Run `./release.sh` with Apple’s command line tools to build both ZIPs and checksums. It only uses the files listed in Files.txt. Run `./TestInstaller.sh` after packaging to test installation, updates and rollback in a temporary directory with simulated login management. The portable installer creates its own key on each Mac. The default ad hoc signature is for local testing. For public distribution set DEVELOPER_ID to your Developer ID Application identity, then [notarize the final app and staple the ticket](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). Repack and verify the final signature, Gatekeeper assessment and checksum. Review the certificate identity for personal details before publishing. A checksum alone cannot authenticate the publisher.
