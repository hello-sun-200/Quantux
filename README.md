# Quantux for macOS

Quantux is a small native macOS desktop companion built for Apple Silicon. It
moves around the desktop and the edges of the current application window,
responds to petting, dragging, treats, and rest, produces procedural sounds,
and supports short multi-turn conversations through DeepSeek.

The name combines **quantum** and **tuxedo**. The project began with my fondness
for the tuxedo cat on the cover of Griffiths and Schroeter's *Introduction to
Quantum Mechanics*, Third Edition.

> Quantux currently targets the Apple Silicon Mac, macOS 26, and Xcode 26 setup
> used by its author. Compatibility with older macOS releases, Intel Macs, or
> other development environments is not promised.

## Run from source

For now, build and run Quantux with Xcode 26. Prebuilt versions may be published
through GitHub Releases once the signing and notarization workflow is stable;
compiled applications will not be committed to the repository.

1. Quit any older copy of Quantux that is running.
2. Open `Quantux.xcodeproj` and run the `Quantux` scheme.
3. When first using window perching, allow Quantux under **System Settings →
   Privacy & Security → Accessibility**.

## Interactions

- Click Quantux to pet it.
- Double-click to open the chat bubble.
- Press and drag to pick it up and put it down.
- Right-click for treats, chat, do-not-disturb mode, settings, and quit.
- Use the menu-bar paw for access to the main actions.

Sound is disabled by default and can be enabled in Settings. Do-not-disturb
mode lets Quantux rest quietly. Bond level only increases; absence is never
punished and does not cause decay.

## DeepSeek

Paste a DeepSeek API key under **Settings → DeepSeek**, select **Save & Test**,
then double-click Quantux to start a conversation. The key is stored in macOS
Keychain and is never written to the project files. Recent conversation turns
and manually pinned memories remain on the local Mac and can be cleared at any
time.

The chat implementation follows DeepSeek's
[multi-turn conversation guide](https://api-docs.deepseek.com/guides/multi_round_chat/)
and [Chat Completion API](https://api-docs.deepseek.com/api/create-chat-completion).
Because JSON Output can occasionally return empty content, Quantux uses natural
text with an optional mood tag and retains compatibility with its earlier JSON
reply format.

Messages containing an explicit search or freshness intent may ask DeepSeek to
use its server-side search capability and append sources to the answer. This is
an experimental feature whose availability depends on the current DeepSeek API
and account. Ordinary conversation does not trigger search, and search may incur
additional API charges.

## Privacy and permissions

Accessibility access is used only to read the visible frontmost window's role,
position, size, and minimized state so that its edges can serve as perches.
Quantux does not read window titles, screen pixels, or keyboard input. Disabling
**Move on windows** lets it run as a regular desktop pet without this permission.

The API key is stored in macOS Keychain. Conversation history, pinned memories,
and pet state are stored in the current user's Application Support directory.
Only when the user actively sends a message are up to 12 recent messages—usually
about six conversational rounds—and pinned memories sent to DeepSeek. See
[`PRIVACY.md`](PRIVACY.md) for the complete summary.

## Development and verification

```sh
open Quantux.xcodeproj
swift test --scratch-path /tmp/QuantuxSwiftBuild
xcodebuild -project Quantux.xcodeproj -scheme Quantux -configuration Release \
  -derivedDataPath /tmp/QuantuxReleaseDerived build
```

Core state and behavior tests live in `Tests/QuantuxCoreTests`. The animation
manifest is `Resources/AnimationManifest.json`, and the transparent action
atlases are stored under `Resources/Generated`.

The current public atlases repeat a clean neutral frame as a temporary,
buildable placeholder. Separately authored frames for individual behaviors will
replace them during future public iterations. Run
`Tools/build_static_public_atlases.py` to rebuild these placeholders.

The artwork tools use Pillow. A temporary virtual environment keeps this
dependency separate from the system Python:

```sh
python3 -m venv /tmp/quantux-art-tools
/tmp/quantux-art-tools/bin/pip install -r Tools/requirements.txt
/tmp/quantux-art-tools/bin/python Tools/validate_sprites.py
```

The public artwork sources and generation record are documented in
[`docs/ASSET_PROVENANCE.md`](docs/ASSET_PROVENANCE.md). This repository does not
contain the cover-derived artwork retained in the private prototype.

## License

Source code, tools, and documentation are available under the permissive
[MIT License](LICENSE). The public mascot concept and its derived PNG atlases are
available under [CC0 1.0](ASSET_LICENSE.md). Both are provided as-is and without
warranty; third-party sources and the exact licensing scope are recorded in the
artwork provenance document.
