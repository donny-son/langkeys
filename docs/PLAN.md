# Plan: dictation at the cursor, and what to bring over from Bilingual

Holding a key to dictate works (`Sources/LangKeys/Dictation`). Next, LangKeys should show what it is
doing where the user is looking, the text cursor, and get the features that make dictation pleasant in
[Bilingual](https://bilingual.dou.so), our iOS and Android keyboard.

Each step below can be released by itself. Try each in a local `./build.sh --install` build first.

## 1. A bubble at the text cursor (built, being tried)

`Cursor/CaretLocator.swift` finds the cursor and `Cursor/CaretBubble.swift` shows the flag after a switch,
and the flag with the bars, dots or warning sign during a dictation. Notch and bubble each have a switch in
Settings → Indicator; both are on by default. With the notch turned off, it still shows a dictation when no
cursor can be found.

The bubble sits above the cursor, not below: macOS puts its own input source sign and the candidates of
Japanese and Chinese input methods there. It follows the cursor five times a second during a dictation, into
another app too, because that is where the text will go.

Checked on macOS 27 (2026-12-31), by asking for the cursor of each kind of field:

| Field | Result |
| --- | --- |
| AppKit text view | cursor, after correcting an empty range that AppKit reports one line too high |
| AppKit text field | cursor |
| WebKit: text area, editable part of a page | cursor |
| Chrome: text area, input | cursor |
| Chrome: editable part of a page | the field only, so the bubble is at its corner |
| Password field | none, on purpose |

**Still open**

- After a line break at the very end of an AppKit text view the bubble is one line too high.
- Electron apps (VS Code, Slack, Discord) build their accessibility tree only when asked
  (`AXManualAccessibility`). LangKeys does not ask: it may slow the app down, or make it switch to its
  screen reader mode. Until that is measured, those apps may show the notch only.
- KakaoTalk, Notes, terminals and two displays need trying by hand.

## 2. Text while speaking (built, being tried)

The bubble grows to show the words so far, on one line with the newest at the end. `Dictation/LiveText.swift`
transcribes the recording again about every 0.6 s. The inserted text still comes from the whole recording.

- A pass looks at the last 28 s at most, and the Mac is busy with it half of the time at most. A pass that
  takes over 2 s ends the live text of that dictation; slow Macs, such as older Intel ones, are untested.
- Letting go cancels a pass. Measured on an Apple silicon Mac: it stops within 0.17 s, and 0.12 s of that is
  spent waiting for the last sound anyway.
- There is no live text without a cursor to show it at, and none in password fields.
- The first words appear after 1.3 to 1.5 s. Below a second of sound the model guesses.
- `LangKeys --transcribe --live ko file.wav` plays a file at the speed of speech and prints each pass.

## 3. Finishing touches on the text (built, being tried)

Undo, the final full stop, filler words, mixed languages per key and the hold time; README has what each
one does.

- **Mixed is off by default.** On Bilingual's five mixed clips it changed one word: "나이스" became "nice" in
  a 2.4 s phrase. The Korean label already wrote the other four mixed.
- **Undo presses ⌘Z**, so it does nothing in a terminal. Deleting character by character would work there, but
  could delete the wrong text.
- **Memory:** each pass left about 8 MB behind until `SpeechExecutor` gave the model a queue with an
  autorelease pool, as in Bilingual. 60 passes now stay under 70 MB instead of reaching 510. It needs macOS 15;
  on macOS 14 live text may still use more memory the longer it runs.

## 4. Dictionary and emoji by voice (built, being tried)

Bilingual's dictionary with its tests, in `Sources/LangKeys/Dictionary` (its README says what was changed). The
Dictionary tab has the user's own words, the built-in ones with a switch each, and import and export as
`spoken -> written` lines. It applies to live and inserted text, for the languages of the mapped keys.

- Emoji by voice came with it: about 1,800 in each language, 2 MB of memory for two languages.
- The built-in words are on by default, as in Bilingual, so "comma" writes ",".

**Correcting in place (built):** ⌃⌥W on a selected word, or the one before the cursor. Apps that do not say
what is selected (Electron) are asked with ⌘C, and the clipboard is put back.

**Later**

- Rewriting a built-in word. The user's own line with the same spoken word already wins over it.
- The built-in Chinese words are in simplified characters, so they do not match for a Traditional keyboard.

## 5. Saved phrases (built)

An address, an email, a reply. ⌃⌥S opens the list at the text cursor; it is also in the menu. Inserted like
a dictation.

## Staying behind

| Not coming | Why |
| --- | --- |
| On-screen keys, haptics, cursor trackpad, paste button | The Mac has these already |
| Session hand-over between app and keyboard | Only needed because of iOS |
| Short10 encoder | Saves memory and time on a phone; the Mac is short of neither |
| TinyASR | More errors than Nano |
| Learnmoji, speed challenge, replays | Games, for the phone app |

## Decisions

- **License:** LangKeys is GPL-3.0 since 2026-12-31, like Bilingual's public source, so code can come over.
- **One copy or two:** start with a copy of the dictionary that names the Bilingual commit it came from. Make
  it a shared Swift package once both apps keep changing it.
