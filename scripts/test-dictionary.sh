#!/bin/bash
# Checks the dictionary: words, marks and emoji that are said and written as something else.
set -euo pipefail
cd "$(dirname "$0")/.."
DIR=Sources/LangKeys/Dictionary
mkdir -p build/test
cp scripts/tests/dictionary_main.swift build/test/main.swift
swiftc -O -swift-version 5 "$DIR"/{Language,Lexicon,EmojiCatalog,EmojiData,LexiconImport,Correction}.swift \
  build/test/main.swift -o build/test/dictionary
build/test/dictionary
