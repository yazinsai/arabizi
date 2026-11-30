<p align="center">
  <img src="assets/mascot.svg" width="160" alt="A smiling keycap cat with the Arabic letter ayn">
</p>

# Arabizi

Type Arabic using Latin letters and numbers, anywhere on your Mac.

<table>
  <thead><tr><th>Type</th><th>Get</th></tr></thead>
  <tbody>
    <tr><td><code>mar7aba</code></td><td dir="rtl">مرحبا</td></tr>
    <tr><td><code>7abibi</code></td><td dir="rtl">حبيبي</td></tr>
    <tr><td><code>bil3arabi</code></td><td dir="rtl">بالعربي</td></tr>
  </tbody>
</table>

Arabizi is a native macOS input method with an inline Arabic preview and a suggestion list. Press **Space** to accept the top suggestion, or choose another with the arrow keys. Everything runs on your Mac. No account, API key, or internet connection is needed after installation.

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="assets/demo.png">
  <img src="assets/demo.gif" alt="Animated illustration of the Arabizi keyboard: typing mar7aba, 7abibi and fikritak shows Arabic suggestions, Space accepts each one, and the down arrow picks حلوة for 7ilwa.">
</picture>

An illustrated demo, not a screen recording. Type `mar7aba`, `7abibi` and `fikritak`, pressing Space to accept each. For `7ilwa`, press ↓ to choose حلوة instead of the top suggestion. The suggestions shown are the keyboard's real output for each spelling. The demo's source is in [demo/](demo/README.md).

## Install on your Mac

Requires macOS 13 or later and a Swift 6 toolchain. Tested on Apple Silicon with macOS 26. Install Xcode 16 or newer, or compatible Xcode Command Line Tools. Run `swift --version` to check your toolchain.

```sh
xcode-select --install
```

After the tools finish installing, clone and build:

```sh
git clone https://github.com/yazinsai/arabizi.git
cd arabizi
swift test --package-path macos
./macos/scripts/build-and-install.sh
```

The installer builds and signs `~/Library/Input Methods/Arabizi.app`, registers it with macOS, and refreshes the input-source list. It uses a Developer ID certificate if you have one; otherwise it signs locally. You do not need an Apple Developer account. This source installation does not include a notarized download.

Enable the keyboard:

1. Open **System Settings → Keyboard → Text Input → Edit…**.
2. Click **+**, choose **Arabic → Arabizi**, then click **Add**.
3. Choose **Arabizi** from the input menu in the menu bar.
4. In TextEdit, type `mar7aba` and press Space. You should see `مرحبا `.

Adding Arabizi in Settings and selecting it for typing are separate steps. A highlighted row in Settings does not mean the keyboard is active.

## Have your coding agent install it

Give an agent with terminal access on your Mac this prompt:

> Install https://github.com/yazinsai/arabizi on this Mac. Read its README and macos/README first. Check the macOS and Swift requirements, clone the repository, run the tests, and build and install the input method. Preserve my other keyboards and shortcuts. Verify the signed installed app and its self-test. Check that Arabizi appears among enabled input sources and in the system switcher. Tell me the minimum System Settings action I must perform if macOS requires manual activation. Verify typing in a real app if your permissions allow it, and distinguish that from the built-in self-test. Do not enable Accessibility or Input Monitoring or change global shortcuts without asking me.

## Use the keyboard

| Key or action | Result |
| --- | --- |
| Type Latin letters and Arabizi numbers | Preview Arabic and show suggestions |
| Space | Accept the highlighted suggestion and add a space |
| ↓ / ↑ | Select the next / previous suggestion |
| Tab / Shift+Tab | Select the next / previous suggestion |
| Click a suggestion | Accept it and add a space |
| Return / Enter | Accept the suggestion without adding a space |
| Esc | Keep the original Latin spelling |
| Backspace | Edit the word being composed |
| `,` / `?` / `;` | Insert `،` / `؟` / `؛` when Arabic punctuation is enabled |

For example, type `salam`, press ↓ to choose an alternative, then Space to accept it. Digits such as `3` and `7` are part of the spelling, so they are not suggestion-selection shortcuts. Pure numbers stay unchanged.

Use your Mac's input-source shortcut to switch keyboards. **Control + Space** is the usual default, but your settings can differ. Check **System Settings → Keyboard → Keyboard Shortcuts → Input Sources**. The installer does not change these shortcuts.

## Privacy and limitations

Arabizi receives input only while you select its keyboard. It does not need Accessibility or Input Monitoring permissions. The Mac keyboard remembers explicit suggestion choices in memory for the current session; it does not save typing history.

Suggestions use spelling rules and word frequencies. They do not understand whole sentences, and dialects, names, and unusual spellings can need correction. Select another suggestion or press Esc to keep Latin text.

## Troubleshooting

- **Arabizi is missing from the input menu:** add it in Keyboard settings, then run `macos/.build/release/arabizi-ctl refresh`. Log out and back in if macOS still has not discovered the app.
- **Typing still produces Latin text:** choose Arabizi from the menu bar. Check with `macos/.build/release/arabizi-ctl current`; it should print `com.arabizi.inputmethod.Arabizi.mode`.
- **The switching shortcut does nothing:** check Input Sources shortcuts in System Settings and confirm both U.S. and Arabizi are enabled. The command-line helper can select Arabizi directly: `macos/.build/release/arabizi-ctl select com.arabizi.inputmethod.Arabizi.mode`.
- **No keyboard layout picture appears in Settings:** this is expected for this input method. The physical keys are interpreted as U.S. QWERTY while Arabizi is active.

See [macOS development and installation details](macos/README.md) for diagnostics and uninstall instructions.

## Browser demo

The repository also includes a browser editor. Run this from the repository root:

```sh
python3 -m http.server 8000
```

Open http://localhost:8000. The browser editor keeps your selected spellings in that browser's local storage.

## Development

```sh
swift test --package-path macos
node test.mjs
```

The native keyboard uses InputMethodKit and a Swift transliteration engine. The browser version uses the JavaScript engine in `translit.js`. Both search a trie of Arabic words using weighted letter mappings and word frequencies. All conversion runs locally.

## License

Code is [MIT licensed](LICENSE). The bundled `words.txt` comes from [FrequencyWords](https://github.com/hermitdave/FrequencyWords), Arabic OpenSubtitles 2018, and is licensed separately under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). See [data attribution](NOTICE.md).
