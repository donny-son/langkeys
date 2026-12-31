# Plan: dictation at the cursor, and what to bring over from Bilingual

Holding a key to dictate works (`Sources/LangKeys/Dictation`). Next, LangKeys should show what it is
doing where the user is looking, the text cursor, and get the features that make dictation pleasant in
[Bilingual](https://bilingual.dou.so), our iOS and Android keyboard.

Each step below can be released by itself. Try each in a local `./build.sh --install` build first.

## 1. A bubble at the text cursor

A small panel just below the cursor, showing the same things as the notch:

- **Switching:** the flag of the new input source, for about a second.
- **Dictating:** the flag with the bars, dots or warning sign, for as long as it lasts.

The notch stays. A setting picks notch, cursor or both; both is the default.

**Finding the cursor.** LangKeys already has the Accessibility permission this needs. Ask the app in
front for its focused element, then use the first of these that gives a usable place:

1. `AXBoundsForRange` of `AXSelectedTextRange`.
2. `AXBoundsForTextMarkerRange` of `AXSelectedTextMarkerRange`, for web pages.
3. The frame of the focused text field: the bubble goes to its lower left corner.
4. Nothing: only the notch shows it, even when the setting says cursor.

A first probe on macOS 27 (2026-12-31), one focused element per app:

| App | Result |
| --- | --- |
| Rex, a terminal | cursor rectangle, 8 × 17 |
| Safari's address field, a native text area | cursor rectangle, 0 wide but with a height |
| Chrome, focus on the page and not in a field | success, but an empty 0 × 0 rectangle |
| Several apps in the background, VS Code among them | no focused element |

So "success" is not enough: a rectangle without a height, or off every screen, counts as no answer.

**To settle while building**

- Text fields in Chrome, and Electron apps (VS Code, Slack, Discord). Electron builds its accessibility
  tree only when asked (`AXManualAccessibility`). Measure what turning that on costs the app first.
- Accessibility coordinates start at the top left of the main display and AppKit's at the bottom left.
  Test with two displays.
- A slow app must not hold up LangKeys: ask off the main thread, with a timeout of about 0.1 s.
- Follow the cursor while dictating by asking a few times a second. Stop when the app in front changes.
- Password fields (`AXSecureTextField`) get no bubble.

New: `Cursor/CaretLocator.swift` and `Cursor/CaretBubble.swift`. `DictationIndicator` is shared with the
notch. `AppDelegate` sends each event to both.

**Done when** the bubble is in the right place in Safari, Chrome, Notes, a terminal, VS Code and
KakaoTalk, or falls back to the notch there, and never takes the focus.

## 2. Text while speaking

The bubble grows to show the words so far. Bilingual transcribes the recording again every 0.6 s, and on
an Apple silicon Mac a pass takes 0.2 to 0.3 s for up to 8 s of speech. The inserted text still comes
from the whole recording.

- Look at the last 28 s at most, and never start a pass while another one runs.
- The final pass must not wait for a live one: cancel that first.
- Drop the full stop at the end of live text, because the sentence goes on.
- Needs step 1. Without a cursor to show it at, there is no live text.

## 3. Finishing touches on the text

| Feature | On the Mac |
| --- | --- |
| Undo a dictation | A button in the bubble for a few seconds. It sends ⌘Z, only while the same app is in front and nothing was typed since |
| Leave out the final full stop | Setting. Reads better in chat |
| Clean or verbatim | Setting. Always clean today |
| Mixed languages | Setting per key: "detect the language" instead of the key's own. Compare both on real mixed speech before choosing a default |
| Hold time | Setting, 0.2 to 1 s. 0.4 s today |

## 4. Dictionary

What a word is written as: "쿠버네티스" becomes "Kubernetes", "느낌표" becomes "!". Of everything in
Bilingual, this probably improves the text most.

- Bring over `Lexicon.swift` with its tests. It needs only Foundation, `Language.swift` and the emoji
  catalog. `SpeechLanguage` here has to be matched to its `Language`.
- Settings get a Dictionary tab: the user's own lines, and the built-in ones with a switch each.
- It applies to the languages of the mapped keys, on live and on inserted text.
- Import and export as `spoken -> written` lines, which Bilingual reads too. That also moves a dictionary
  from phone to Mac without an account or a server.
- Later: correct a word in place. Select it, press a shortcut, type it correctly in the bubble, and it is
  replaced and added (`Correction.swift`).

## 5. Emoji and saved phrases

- **Emoji by voice:** "하트 이모지", "heart emoji". Comes with the dictionary, about 1,800 emoji in 14
  languages. The table adds about 0.8 MB of source.
- **Saved phrases:** an address, an email, a reply. A list in the menu, inserted like a dictation.

## Staying behind

| Not coming | Why |
| --- | --- |
| On-screen keys, haptics, cursor trackpad, paste button | The Mac has these already |
| Session hand-over between app and keyboard | Only needed because of iOS |
| Short10 encoder | Saves memory and time on a phone; the Mac is short of neither |
| TinyASR | More errors than Nano, and its GPL would apply to all of LangKeys |
| Learnmoji, speed challenge, replays | Games, for the phone app |

## Decisions needed

1. **Code from Bilingual in this repository.** LangKeys is public and has no license; Bilingual's public
   source is GPL-3.0. DOU has to agree to its files being published here, and LangKeys should get a license.
   This blocks steps 4 and 5, not 1 to 3.
2. **One copy or two.** Start with a copy of the dictionary that names the Bilingual commit it came from.
   Make it a shared Swift package once both apps keep changing it.
