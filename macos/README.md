# macOS input method

For first-time setup and an agent installation prompt, see the [main README](../README.md).

## Build and install

Use macOS 13 or newer with Swift 6, supplied by Xcode 16 or newer or compatible Command Line Tools.

From the repository root:

```sh
swift test --package-path macos
./macos/scripts/build-and-install.sh
```

The script stages and signs the app before replacing `~/Library/Input Methods/Arabizi.app`. It registers the bundle and refreshes the input-source cache without changing your keyboard-switching shortcuts.

The default signer is an available Developer ID Application certificate, or a local ad-hoc signature if none exists. To explicitly use a local signature:

```sh
ARABIZI_CODESIGN_IDENTITY=- ./macos/scripts/build-and-install.sh
```

Add **Arabic → Arabizi** in **System Settings → Keyboard → Text Input → Edit… → +**. Select Arabizi from the menu bar input menu. If it is not listed, log out and log back in once.

## Verify installation

```sh
codesign --verify --deep --strict "$HOME/Library/Input Methods/Arabizi.app"
"$HOME/Library/Input Methods/Arabizi.app/Contents/MacOS/Arabizi" --self-test
macos/.build/release/arabizi-ctl list
macos/.build/release/arabizi-ctl current
```

The self-test sends events to the controller and a test text view. It checks conversion, alternatives, click-to-select with a trailing space, and shortcut pass-through. It does not test physical keyboard dispatch or third-party application compatibility. Do not run it while composing a word.

After enabling Arabizi, verify the actual keyboard in TextEdit:

1. Choose Arabizi from the input menu.
2. Type `mar7aba`, then Space. Expect `مرحبا `.
3. Type `salam`, press ↓, then Space. Confirm the alternative is inserted with a space.
4. Click a suggestion. Confirm it inserts a space. Return accepts without a space.
5. Switch to U.S. and back using your configured input-source shortcut.

## Diagnose input-source registration

```sh
macos/.build/release/arabizi-ctl list --all
macos/.build/release/arabizi-ctl is-enabled com.arabizi.inputmethod.Arabizi.mode
macos/.build/release/arabizi-ctl refresh
macos/.build/release/arabizi-ctl select com.arabizi.inputmethod.Arabizi.mode
```

`refresh` temporarily enables and disables an unused built-in layout to refresh macOS's input-source list. The helper cannot substitute for first-time activation in System Settings on all macOS versions.

Third-party input methods can appear in `com.apple.inputsources` rather than the older HIToolbox preference list. Missing entries in the older list alone do not prove activation failed. InputMethodKit keyboards do not have a static keyboard-layout preview in Settings.

## Components

- `ArabiziCore` contains the transliterator and composition session.
- `Arabizi` supplies the InputMethodKit app, inline marked text, and suggestion panel.
- `arabizi-ctl` registers and inspects input sources.
- `words.txt` is copied from the repository root into the app. Its separate license is documented in [NOTICE.md](../NOTICE.md).

The keyboard works offline. Explicit suggestion choices stay in memory for the session. Command, Control, and Option shortcuts pass through to the application.

## Uninstall

Switch to U.S. or another keyboard first. Remove Arabizi from **System Settings → Keyboard → Text Input → Edit…**. Then remove the installed app:

```sh
pkill -x Arabizi || true
rm -rf "$HOME/Library/Input Methods/Arabizi.app"
```

Log out and back in if the input menu retains a stale entry. Your source checkout and other keyboards remain unchanged.
