# Dictionary

`Lexicon`, `Language`, `EmojiCatalog`, `EmojiData`, `LexiconImport` and `Correction` come from
[Bilingual](https://github.com/douinc/bilingual-source) at commit `96226a2` (GPL-3.0, like LangKeys), so a word is
written the same way on the phone and on the Mac. Take changes over from there where possible.

Changed here:

- `Lexicon`: emoji by voice can be turned off as a whole (`writesEmoji`).
- `LexiconImport`: the prompt says LangKeys; `lines` writes what `parse` reads, `unwrap` takes off one pair of marks; the lengths have names.

`UserDictionary.swift`, `DictionaryView.swift` and `WordCorrector.swift` are LangKeys' own. `scripts/test-dictionary.sh` runs Bilingual's
tests, without those for its games and its keyboard.

`EmojiData` is generated from Unicode CLDR 49, under the
[Unicode License](https://www.unicode.org/license.txt).
