# 🎏 LangKeys

https://github.com/user-attachments/assets/e6bf3f73-97b2-4fe5-a6be-6321ff793f76

Tap a modifier key **on its own** to switch keyboard input source. Hold it as part of a shortcut
(⌘C, ⌥←) and nothing happens. Hold it on its own to [dictate](#dictation) in that key's language,
offline.

![Right ⌘ and Right ⌥ mapped to 🇺🇸 and 🇰🇷](assets/example-image.png)

Out of the box, Right ⌘ and Right ⌥ map to your first two input sources. A flag pops out of the
notch on each switch.

## Install

```sh
./build.sh --install     # build, copy to /Applications, launch
```

Then grant **System Settings → Privacy & Security → Accessibility → LangKeys**. The app polls
every two seconds, so it starts working as soon as the toggle flips.

`build.sh` makes a separate app, **LangKeys Staging**; see [Staging builds](#staging-builds).

## Use

The menu bar shows the current input source's flag. Clicking it gives you a row per modifier key
(Right/Left ⌘ ⌥ ⇧ ⌃ and Fn) with a submenu of your enabled input sources, plus **Enabled**,
**Show Flag in Notch**, **Open at Login**, and **Settings…** (⌘,).

Settings has four tabs: **Keys** (mappings and notch side), **Dictation**, **Indicator** (bubble at the text
cursor, notch flag on/off, stay visible or auto-hide after 0.5–6s, opening the notch with the pointer), **General** (pause, hide menu bar icon, login item, quit).

The menu bar icon can be hidden entirely — open settings from the notch, or relaunch
LangKeys from Spotlight.

## Dictation

Hold a mapped key on its own for 0.4 seconds (adjustable), speak, and let go. The text goes in at the cursor, in
the language of that key, and the input source stays as it was. It is off until you press
**Settings → Dictation → Download Speech Model** (about 530 MB, once) and allow the microphone.

- The notch and a bubble at the text cursor show how it is going, next to the language's flag: gray bars while the microphone opens,
  red bars while it listens, dots while it transcribes.
- Pressing another key, clicking, or adding a second modifier cancels, so slow shortcuts still work.
- Nothing you say leaves the Mac. Only the model download uses the network.
- It writes Arabic, Chinese, Dutch, English, French, German, Greek, Italian, Japanese, Korean, Polish,
  Portuguese, Spanish and Vietnamese. English words inside a Korean sentence mostly stay English.
  Holding a key of any other language does what a tap does.
- Text is pasted, and the clipboard gets its contents back 0.7 seconds later.
- A dictation ends by itself after five minutes. A recording without speech types nothing.
- It needs macOS 14. An Intel Mac should run it, but that has not been tried.

The model is [Cohere Transcribe 2.0 Nano](https://huggingface.co/douinc/cohere-transcribe-2.0-nano-coreml)
(Apache 2.0), from a pinned revision with every file checked against its hash. It is stored in
`~/Library/Application Support/LangKeys/SpeechModel` and runs on the CPU, at about 0.2 s for a short
sentence on Apple silicon. To try it on recordings:

```sh
"./build/LangKeys Staging.app/Contents/MacOS/LangKeys" --transcribe ko clip.wav
```

## Languages

LangKeys has no language list of its own — it picks up whatever you enable in **System Settings →
Keyboard → Input Sources**, and works out the flag from the input source's language. That covers
every one of the 135 languages macOS ships a keyboard for:

| | | | |
|---|---|---|---|
| 🇯🇵 Ainu | 🇫🇷 French | 🇱🇹 Lithuanian | 🇮🇳 Sanskrit |
| 🇬🇭 Akan | 🇬🇳 Fula | 🇸🇪 Lule Sami | 🇮🇳 Santali |
| 🇦🇱 Albanian | 🇬🇪 Georgian | 🇺🇸 Lushootseed | 🇷🇸 Serbian |
| 🇪🇹 Amharic | 🇩🇪 German | 🇲🇰 Macedonian | 🇵🇰 Sindhi |
| 🇺🇸 Apache, Western | 🇬🇷 Greek | 🇮🇳 Maithili | 🇱🇰 Sinhala |
| 🇸🇦 Arabic | 🇮🇳 Gujarati | 🇲🇾 Malay | 🇫🇮 Skolt Sami |
| 🇦🇲 Armenian | 🇭🇹 Haitian Creole | 🇮🇳 Malayalam | 🇸🇰 Slovak |
| 🇮🇳 Assamese | 🇳🇬 Hausa | 🇲🇹 Maltese | 🇸🇮 Slovenian |
| 🇮🇶 Assyrian | 🇺🇸 Hawaiian | 🇮🇶 Mandaic | 🇸🇪 South Sámi |
| 🇦🇿 Azerbaijani | 🇮🇱 Hebrew | 🇮🇳 Manipuri | 🇪🇸 Spanish |
| 🇧🇩 Bangla | 🇮🇳 Hindi | 🇳🇿 Māori | 🇸🇪 Swedish |
| 🇧🇾 Belarusian | 🇨🇳 Hmong | 🇮🇳 Marathi | 🇹🇯 Tajik |
| 🇮🇳 Bodo | 🇭🇺 Hungarian | 🇨🇦 Mi’kmaw | 🇲🇦 Tamazight |
| 🇧🇬 Bulgarian | 🇮🇸 Icelandic | 🇲🇳 Mongolian | 🇮🇳 Tamil |
| 🇲🇲 Burmese | 🇳🇬 Igbo | 🇺🇸 Mvskoke | 🇮🇳 Telugu |
| 🇭🇰 Cantonese | 🇫🇮 Inari Sami | 🇬🇳 N’Ko | 🇹🇭 Thai |
| 🇺🇸 Cherokee | 🇷🇺 Ingush | 🇺🇸 Navajo | 🇨🇳 Tibetan |
| 🇺🇸 Chickasaw | 🇨🇦 Inuktitut | 🇳🇵 Nepali | 🇹🇴 Tongan |
| 🇨🇳 Chinese (Simplified) | 🇮🇪 Irish | 🇺🇸 Nez Perce | 🇹🇷 Turkish |
| 🇹🇼 Chinese (Traditional) | 🇮🇹 Italian | 🇳🇴 North Sámi | 🇹🇲 Turkmen |
| 🇺🇸 Chochenyo | 🇯🇵 Japanese | 🇳🇴 Norwegian Bokmål | 🇺🇦 Ukrainian |
| 🇺🇸 Choctaw | 🇩🇿 Kabyle | 🇮🇳 Odia | 🇸🇪 Ume Sámi |
| 🇷🇺 Chuvash | 🇮🇳 Kannada | 🇺🇸 Osage | 🇵🇰 Urdu |
| 🇭🇷 Croatian | 🇮🇳 Kashmiri | 🇦🇫 Pashto | 🇨🇳 Uyghur |
| 🇨🇿 Czech | 🇰🇿 Kazakh | 🇮🇷 Persian | 🇺🇿 Uzbek |
| 🇩🇰 Danish | 🇰🇭 Khmer | 🇸🇪 Pite Sámi | 🇦🇫 Uzbek (Afghan) |
| 🇲🇻 Dhivehi | 🇷🇺 Kildin Sámi | 🇵🇱 Polish | 🇻🇳 Vietnamese |
| 🇮🇳 Dogri | 🇮🇳 Konkani | 🇧🇷 Portuguese | 🇮🇳 Wancho |
| 🇳🇱 Dutch | 🇰🇷 Korean | 🇮🇳 Punjabi | 🇬🇧 Welsh |
| 🇧🇹 Dzongkha | 🇹🇷 Kurdish | 🇮🇩 Rejang | 🇲🇽 Wixárika |
| 🇺🇸 English | 🇮🇶 Kurdish (Sorani) | 🇲🇲 Rohingya | 🇨🇦 Wolastoqey |
| 🇪🇪 Estonian | 🇰🇬 Kyrgyz | 🇷🇴 Romanian | 🇮🇱 Yiddish |
| 🇫🇴 Faroese | 🇱🇦 Lao | 🇷🇺 Russian | 🇳🇬 Yoruba |
| 🇫🇮 Finnish | 🇱🇻 Latvian | 🇼🇸 Samoan | |

Flags come from the language's most likely region, so 🇺🇸 covers `en` and 🇧🇷 covers `pt` unless the
input source names a region of its own (British is 🇬🇧, Canadian French is 🇨🇦). A language with no
sensible flag falls back to a two-letter badge — Unicode Hex Input, which belongs to no language,
shows `UN`.

Every layout for a language shares that language's flag: 2-Set Korean, 3-Set Korean, and
GongjinCheong Romaja are all 🇰🇷, and you can map any of them to a key. Only nine input sources can
be mapped at once, one per modifier key.

## Updates

LangKeys checks GitHub for a new release once a day and offers to install it; **Check for
Updates…** in the menu asks immediately. Turn the daily check off in **Settings → General**.

An update is only installed if it is signed by the same Developer ID team as the copy already
running *and* passes Gatekeeper, which means Apple notarized it. HTTPS proves the download came
from GitHub, not that it deserves to replace your app — the signature check is what does that.
[Staging builds](#staging-builds) do not check for updates.

## Releasing

Tagging pushes a release through `.github/workflows/release.yml`:

```sh
# bump CFBundleShortVersionString in Resources/Info.plist first — the tag must match
# release notes come from docs/releases/<version>.md, if that file exists
git tag v1.1 && git push origin v1.1
```

The workflow builds universal, signs, notarizes, staples, and publishes both the DMG (for people
installing by hand) and the zip (which the in-app updater downloads). It needs these repository
secrets: `DEVELOPER_ID_CERTIFICATE_P12` (base64 of the exported .p12), its
`DEVELOPER_ID_CERTIFICATE_PASSWORD`, plus `APPLE_API_KEY` (the .p8 contents), `APPLE_API_KEY_ID`,
`APPLE_API_ISSUER`, and `APPLE_TEAM_ID`. `./build.sh --release` produces the same two files
locally.

## Staging builds

Every build but `--release` makes **LangKeys Staging**, so it is clear which one is running:

- a red strip on the app icon, red tape on the notch, and a red `STG` in the menu bar
- its version and commit at the top of the menu and in **Settings → General**, such as
  `2.0-staging (6d4c81a+)`; the plus means changes that were not committed
- its own identifier (`so.dou.langkeys.staging`), so it installs beside the release and never replaces
  it. It starts with a copy of the release's settings and keeps its own from then on; the speech model
  is shared.

Only one of the two runs: opening one quits the other. Staging builds do not update themselves.

They are signed with the first Apple Development certificate in the keychain, which lets macOS keep the
Accessibility and microphone permissions across rebuilds. Pick another with `LANGKEYS_SIGN_IDENTITY`.
Without a certificate the build is signed ad hoc, and macOS asks again after every build.

## Build options

```sh
./build.sh               # build/LangKeys Staging.app
./build.sh --install     # also install it in /Applications and open it
./build.sh --dmg         # staging DMG, for your own machines
./build.sh --release     # LangKeys itself: Developer ID + notarized DMG, for other people
```

Builds are universal (arm64 + x86_64) when full Xcode is installed. With only the Command Line
Tools there's no `xcbuild`, so the script builds for this machine's own architecture instead —
fine for `--install` and `--dmg` on your own Macs, and `--release` warns that the DMG won't run
elsewhere.

`--release` reads App Store Connect credentials from a gitignored `.env` (see `.env.example`):
`APPLE_API_KEY` (path or key contents), `APPLE_API_KEY_ID`, `APPLE_API_ISSUER`, `APPLE_TEAM_ID`.
It notarizes in two passes — app first, then the DMG built from the stapled app — so the app still
launches when copied out and first run offline.

## Text options

In **Settings → Dictation**:

- **End with a full stop**: turn it off for chat. `?`, `!` and an ellipsis stay.
- **Keep filler words and repetitions**: off, "um" and repeated words are left out where the model
  notices them.
- **Offer to undo at the text cursor**: for 4 seconds after the text went in, an **Undo** button takes it
  back by pressing ⌘Z. It goes away as soon as you type, click or change apps. Apps without ⌘Z, such as
  terminals, ignore it.
- **Hold for**: how long a key is down before it dictates, 0.2 to 1 second.
- **Mixed**, per key: the model works out the language itself. Longer sentences come out mixed either way;
  this keeps short phrases like "그거 완전 nice 하네요" from becoming "나이스".

## Dictionary

**Settings → Dictionary** holds words that dictation should write differently:

- **Your words:** 쿠버네티스 → Kubernetes. Only whole words are replaced, and a Korean particle stays:
  쿠버네티스를 becomes Kubernetes를.
- **Built-in words:** "느낌표" or "exclamation mark" writes "!", "줄 바꿈" or "new line" starts a line. Each one
  has a switch.
- **Emoji by name:** "하트 이모지" or "heart emoji" writes ❤️. "Heart" alone stays a word.

**Correct a word in place:** select a misheard word in any app, press ⌃⌥W, write it correctly and press Return.
It is replaced and added to your words. With nothing selected, the word before the cursor is taken. In a
terminal it is only added, because text there cannot be replaced. The shortcut can be changed or turned off.

**Import & Export** moves words as lines of `spoken -> written`, through the clipboard or a text file. The
phone app [Bilingual](https://github.com/douinc/bilingual-source) reads the same lines, but cannot export its own yet. It can also copy
a prompt that asks your AI assistant for the names and terms you use.

Run `scripts/test-dictionary.sh` after changing it.

## Saved phrases

An address, an email, a reply: add them in **Settings → Phrases**, press ⌃⌥S in any app and pick one with the
arrows or its number. It is pasted like a dictation, with the same **Undo** button. The list is also in the
menu bar menu, and the shortcut can be changed or turned off.

## At the notch

Bring the pointer to the notch and it grows into a small panel with the current input source and a
**Settings** button; it closes when the pointer leaves. During a dictation it stays closed. On a display
without a notch this works while the flag is showing. Turn it off in **Settings → Indicator**.

## At the text cursor

A small bubble above the text cursor shows the flag for a moment after a switch, and how a dictation is
going. LangKeys asks the app in front where its cursor is, with the Accessibility permission it already
has; it reads positions, and text only when you correct a word. Apps that do not answer get the notch only, and password fields
get no bubble. Turn it off in **Settings → Indicator**.

While you dictate, the bubble also shows the words so far. They may still change: the text that goes in
is worked out from the whole recording when you let go. This has its own switch in the same place.

## How it works

`EventTapController` installs a listen-only `CGEvent` tap on `flagsChanged`, `keyDown`, and mouse
downs. Left and right keys are tracked separately via each key's device-dependent flag bit. A
pending modifier is discarded the moment any other key, click, or second modifier arrives; only a
clean press→release fires `TISSelectInputSource`, and one that is still down after the hold time starts a
dictation (`Dictation/`). The tap never delays or swallows keystrokes, and
re-arms itself if macOS disables it.

Preview the notch HUD without pressing anything:

```sh
"./build/LangKeys Staging.app/Contents/MacOS/LangKeys" --preview-notch
```

Window and notch geometry (`NotchShape`, `NotchGeometry`, `NotchPanel`) are adapted from
[TheBoredTeam/boring.notch](https://github.com/TheBoredTeam/boring.notch), itself drawing on
[DynamicNotchKit](https://github.com/MrKai77/DynamicNotchKit).

`Sources/CohereASR` is the Cohere pipeline of
[FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache 2.0); its README says what was changed.

## Notes

- Swap the app icon for any emoji: `swift scripts/make-icon.swift 🐙 && ./build.sh --install`
- Mappings live in `UserDefaults` under `so.dou.langkeys` (`so.dou.langkeys.staging` for staging builds).
- Requires macOS 13+ (14+ for dictation).

## License

[GPL-3.0](LICENSE). `Sources/CohereASR` comes from FluidAudio under the
[Apache License 2.0](Sources/CohereASR/LICENSE), and the dictionary from
[Bilingual](https://github.com/douinc/bilingual-source). Emoji names are from Unicode CLDR, under the
[Unicode License](https://www.unicode.org/license.txt).
