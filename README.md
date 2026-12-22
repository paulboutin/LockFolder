<p align="center">
  <img src="Docs/AppIcon.png" width="112" alt="">
</p>
<h1 align="center">Lock Directory</h1>
<p align="center">Right-click a folder in Finder to protect it with a password.</p>
<p align="center">
  <strong><a href="https://github.com/paulboutin/LockFolder/releases/latest/download/LockFolder.dmg">Download for Mac</a></strong> ·
  <a href="#install-on-mac">Install</a> ·
  <a href="https://github.com/paulboutin/LockFolder/releases/latest">Release notes</a> ·
  <a href="https://github.com/paulboutin/LockFolder/issues/new/choose">Report an issue</a>
</p>

Lock Directory makes an editable, AES-256 encrypted disk image using macOS tools. Finder shows the original name and a gold padlock. Double-click to unlock, work on your files, then eject the drive to lock them again. You can still open the image after uninstalling the app.

<p align="center">
  <img src="Docs/LockDirectory.png" width="550" alt="Lock Directory password window for Travel Documents with Move original to Trash after verification checked">
</p>

## Install on Mac

**macOS 26 or later · Apple silicon and Intel · [Download LockFolder.dmg](https://github.com/paulboutin/LockFolder/releases/latest/download/LockFolder.dmg)**

1. Open **LockFolder.dmg** and drag **Lock Directory** to **Applications**. Finish any active operation before replacing an older copy.
2. Eject the installer and open **Lock Directory** from Applications. Choose a folder or cancel to use the Finder menu later.
3. Right-click a folder in Finder and choose **Lock Directory**. If Finder groups the command under **Services**, look there. If the menu hasn't updated yet, you can always open the app directly.

This release is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. Review [Apple’s guidance on downloaded apps](https://support.apple.com/en-us/102445) before deciding whether to open it. You can also [build from source](CONTRIBUTING.md#build-from-source).

<details>
<summary>Verify the download</summary>

Save [LockFolder.dmg.sha256](https://github.com/paulboutin/LockFolder/releases/latest/download/LockFolder.dmg.sha256) alongside the disk image and run these commands in Terminal.

```sh
cd ~/Downloads
shasum -a 256 -c LockFolder.dmg.sha256
```

Expect `LockFolder.dmg: OK`. If verification fails, discard the download and check that both files came from the same release.

</details>

## Lock and unlock a folder

<img align="right" width="84" src="Docs/LockedFolder.png" alt="Blue folder with a gold padlock">

1. Start with a local folder and a backup. Close files and pause syncing while the copy runs. Make sure you have room for a second copy.
2. Select **Lock Directory**, enter a long, unique password twice, and store it safely. **There is no password recovery.**
3. Leave **Move original to Trash after verification** checked to remove the unencrypted folder from its current location. Uncheck it to keep both. Finder selects the locked copy when the operation finishes.
4. Double-click the locked copy, enter your password and open the folder on the mounted drive. Leave Keychain saving off if you want a prompt each time. **Eject the drive when you're done.** Closing the Finder window leaves it unlocked.

**The original remains readable in Trash.** Verify your files and password before permanently removing it. Backups, cloud copies and files referenced by external links remain outside the image.

## What gets protected

- **Contents.** The app uses an Apple sparse image formatted as APFS. It grows as needed to a capacity of 64 GB or about twice the source size, whichever is larger. Actual storage depends on free space.
- **Name and icon.** Finder displays `Records.asif` as **Records**. The name is public. Showing all extensions or transferring the file through a service that strips Finder metadata can expose the extension or remove the custom icon. The image remains encrypted.
- **Verification.** The app confirms the encryption settings, copies the folder, ejects the volume and mounts it read-only. It compares directory entries, file bytes, resource forks and link targets. It checks for changes again before moving the original to Trash. It never empties Trash or overwrites a preexisting image. Active edits can still race the copy, and verification does not cover every permission or extended attribute.
- **Privacy.** The app works locally. It passes the password to diskutil through a pipe and does not store it, put it in command-line arguments, or send files to a server.

If an operation is interrupted, check Disk Utility for a temporary mounted volume. Eject it before removing an incomplete image in a hidden `.LockFolder-…` directory beside the original. To uninstall the app, move **Lock Directory** from Applications to Trash.

## Contribute

[Report a bug or request a feature](https://github.com/paulboutin/LockFolder/issues/new/choose) using sample data. Start changes from **development** and target that branch with your pull request. See the [contributing and release guide](CONTRIBUTING.md).

## License

[MIT](LICENSE) © 2026 Paul Boutin
