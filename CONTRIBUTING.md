# Contributing to Lock Directory

Use disposable folders and passwords in tests. Never post real passwords, personal files, or identifying paths in a public issue.

## Build from source

Use macOS 26 or later with Xcode 26 or later and its command-line tools selected. No external packages are needed.

```sh
git clone https://github.com/paulboutin/LockFolder.git
cd LockFolder
Tools/build.sh
Tests/run.sh
open ".build/Lock Directory.app"
```

The build produces an ad hoc signed universal app. Drag it to Applications to register the built-in Finder service, or use `./install.sh` for a per-user install. Keep one installed copy. If you previously installed the experimental Automator service, remove only that old `~/Library/Services/Lock Directory.workflow` to avoid duplicate menu entries.

Tests use real encrypted disk images under a temporary directory. An incorrect passphrase message is expected in the wrong-password test. For manual testing, right-click a sample folder in Finder, verify the name in the prompt, and lock it with the Trash option disabled. Unlock, edit, eject and reopen the image. Repeat with another sample using the default option and confirm the original is recoverable in Trash.

## Send a pull request

1. Create a short-lived branch from the latest `development`. Include a regression test with bug fixes when practical.
2. Open a pull request against `development`. Include your test results and screenshots for UI changes. Contributions are covered by the [MIT license](LICENSE).
3. Resolve review conversations and keep your branch current. Both protected branches require **Branch policy** and **Mac build and tests**. Pull request jobs have read-only repository permissions.

## Release for Mac

1. In a development PR, increment `CFBundleShortVersionString` (three numbers) and `CFBundleVersion` in `Resources/Info.plist`. For a local package run `Tools/build.sh`, `Tests/run.sh`, then `Tools/package.sh`.
2. Run [Release for Mac](https://github.com/paulboutin/LockFolder/actions/workflows/release.yml) on `development` with **Publish** unchecked for a test build. The workflow artifact expires after seven days.
3. [Promote development to main](https://github.com/paulboutin/LockFolder/compare/main...development?expand=1) with a pull request and a merge commit. Keep both branches.
4. Run **Release for Mac** on protected `main` and check **Publish**. Only the publishing job can write to the repo. It rejects reused version tags and a stale main commit. The release includes `LockFolder.dmg` and `LockFolder.dmg.sha256`.
5. Download both assets through the [README](README.md#install-on-mac). Check the hash, mount the image, verify the signature and test the installed app. The workflow uses ad hoc signing and does not submit to Apple.
