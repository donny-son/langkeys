import Foundation

var failed = 0
func check(_ lexicon: Lexicon, _ text: String, _ want: String) {
    let got = lexicon.apply(text)
    if got != want {
        failed += 1
        print("FAIL \(text) → \(got.debugDescription), want \(want.debugDescription)")
    }
}

let mine = [
    LexiconEntry(spoken: "쿠버네티스", written: "Kubernetes"),
    LexiconEntry(spoken: "디플로이먼트", written: "deployment"),
    LexiconEntry(spoken: "kubernetes", written: "Kubernetes"),
    LexiconEntry(spoken: "하하", written: "하하"),
    LexiconEntry(spoken: "슬래시", written: "/"),
]
let ko = Lexicon(languages: [.korean, .english], entries: mine)

// Marks join the word before; the model's own full stop gives way.
check(ko, "안녕하세요 느낌표", "안녕하세요!")
check(ko, "안녕하세요 느낌표.", "안녕하세요!")
check(ko, "좋아요. 느낌표", "좋아요!")
check(ko, "진짜요, 물음표. 네 마침표", "진짜요? 네.")
check(ko, "뭐라고? 느낌표", "뭐라고?!")
check(ko, "글쎄. 쩜쩜쩜", "글쎄...")
check(ko, "글쎄 쩜쩜", "글쎄..")
check(ko, "글쎄 쩜 쩜 쩜", "글쎄...")
check(ko, "음... 물음표", "음...?")
check(ko, "느낌표", "!")
// Only whole words.
check(ko, "느낌표를 붙여 주세요", "느낌표를 붙여 주세요")
check(ko, "점점 좋아진다", "점점 좋아진다")
check(ko, "물결표시", "물결표시")
// Laughter.
check(ko, "진짜 웃겨 크크", "진짜 웃겨 ㅋㅋ")
check(ko, "진짜 웃겨 크크크.", "진짜 웃겨 ㅋㅋㅋ.")
check(ko, "크 크 크 웃기다", "ㅋㅋㅋ 웃기다")
check(ko, "크크크크", "크크크크")
// The user's line wins over the one the app brings.
check(ko, "하하 그래", "하하 그래")
check(ko, "하하하 그래", "ㅎㅎㅎ 그래")
// Brackets and quotation marks.
check(ko, "회의 괄호 열고 내일 괄호 닫고 참석", "회의 (내일) 참석")
check(ko, "회의 괄호열고 내일 괄호닫고.", "회의 (내일).")
check(ko, "대괄호 열고 공지 대괄호 닫고 내일 휴무", "[공지] 내일 휴무")
check(ko, "꺾쇠 열고 제목 꺽새 닫고", "<제목>")
check(ko, "그가 따옴표 안녕 따옴표 라고 했다", "그가 \"안녕\" 라고 했다")
check(ko, "50 퍼센트.", "50%.")
check(ko, "아이디 골뱅이 지메일", "아이디@지메일")
check(ko, "안녕 물결", "안녕~")
check(ko, "첫째. 줄 바꿈. 둘째", "첫째.\n둘째")
check(ko, "첫째 줄바꿈 둘째", "첫째\n둘째")
check(ko, "앤드 슬래시 오어", "앤드/오어")
// The user's words keep a particle; a mark with one is a word.
check(ko, "쿠버네티스를 디플로이먼트에서 본다", "Kubernetes를 deployment에서 본다")
check(ko, "쿠버네티스.", "Kubernetes.")
check(ko, "kubernetes가 죽었어", "Kubernetes가 죽었어")
check(ko, "퍼센트를 계산", "퍼센트를 계산")
// English, whatever the capitals.
check(ko, "That's great exclamation mark. And then", "That's great! And then")
check(ko, "Really Question Mark", "Really?")
check(ko, "wait dot dot dot what", "wait... what")
check(ko, "see open paren note close paren.", "see (note).")
check(ko, "he said open quote hi close quote.", "he said \"hi\".")
check(ko, "one new line two", "one\ntwo")
check(ko, "name at sign example", "name@example")
check(ko, "a new deadline", "a new deadline")
check(ko, "오늘 미팅에서 deployment pipeline 얘기했는데", "오늘 미팅에서 deployment pipeline 얘기했는데")

// Lines turned off, and the other languages.
let off = Lexicon(languages: [.korean, .english], disabled: ["ko:하하", "en:comma"])
check(off, "하하 comma", "하하 comma")
check(off, "하하하", "ㅎㅎㅎ")

// A line of the app the user rewrote: said their way only, joined as before.
let rewritten = Lexicon(
    languages: [.korean, .english],
    changed: ["ko:쩜쩜쩜": LexiconEntry(spoken: "점 세 개", written: "..."), "ko:크크": LexiconEntry(spoken: "크크", written: "ㅋ")])
check(rewritten, "글쎄 점 세 개", "글쎄...")
check(rewritten, "글쎄 쩜쩜쩜", "글쎄 쩜쩜쩜")
check(rewritten, "웃겨 크크", "웃겨 ㅋ")
check(rewritten, "안녕 느낌표", "안녕!")

let es = Lexicon(languages: [.spanish, .french])
check(es, "Hola signo de exclamación.", "Hola!")
check(es, "hola signo de exclamacion", "hola!")
check(es, "Bonjour point d’exclamation", "Bonjour\u{202F}!")
check(es, "Ça va point d'interrogation.", "Ça va\u{202F}?")
check(es, "uno coma dos", "uno, dos")
check(es, "느낌표", "느낌표")

let de = Lexicon(languages: [.german, .dutch])
check(de, "Hallo ausrufezeichen", "Hallo!")
check(de, "Klammer auf morgen Klammer zu", "(morgen)")
check(de, "hallo vraagteken", "hallo?")

check(Lexicon(languages: []), "느낌표", "느낌표")

// Voice emoji: every language has the first twelve and Unicode's list, with local commands.
let symbols = Set(["❤️", "😊", "👍", "🔥", "😢", "😂", "😍", "🙏", "👏", "🎉", "✨", "👋"])
for language in Language.allCases {
    let lines = Lexicon.emojiPresets(for: language)
    let dictionary = Lexicon(languages: [language])
    if !symbols.isSubset(of: Set(lines.map(\.written))) || lines.count < 1800 || Set(lines.map(\.id)).count != lines.count {
        failed += 1
        print("FAIL emoji coverage or duplicate identifiers for \(language)")
    }
    for line in lines {
        for phrase in line.spoken {
            check(dictionary, phrase + ".", line.written)
            check(dictionary, phrase + "。", line.written)
            check(dictionary, "a \(phrase)! b", "a \(line.written)! b")
        }
    }
    let table = EmojiCatalog.table(for: language)
    for symbol in EmojiCatalog.popular + EmojiCatalog.riddles.flatMap({ $0 }) where table.line(for: symbol) == nil {
        failed += 1
        print("FAIL \(symbol) of a game has no command in \(language)")
    }
}
let bilingual = Lexicon(languages: [.korean, .english])
check(bilingual, "하트이모지 웃는얼굴 이모지 엄지 척 이모지 불 이모지 우는 얼굴 이모지", "❤️ 😊 👍 🔥 😢")
check(bilingual, "Great THUMBS UP EMOJI 하트 이모지 느낌표", "Great 👍 ❤️!")
check(bilingual, "하트 이모지를 설명해", "하트 이모지를 설명해")
check(bilingual, "heart fire thumbs up 하트 불 엄지척 emoji de fuego", "heart fire thumbs up 하트 불 엄지척 emoji de fuego")
check(Lexicon(languages: [.spanish, .french]), "emoji de corazon emoji feu", "❤️ 🔥")
check(Lexicon(languages: [.german, .italian]), "Daumen-hoch-Emoji emoji cuore", "👍 ❤️")
check(Lexicon(languages: [.portuguese, .dutch]), "emoji de joinha hartje emoji", "👍 ❤️")
let heartID = "en:heart emoji"
check(Lexicon(languages: [.english], disabled: [heartID]), "heart emoji red heart emoji", "heart emoji red heart emoji")
let blue = LexiconEntry(spoken: "blue heart emoji", written: "💙")
check(Lexicon(languages: [.english], changed: [heartID: blue]), "heart emoji blue heart emoji", "heart emoji 💙")
check(Lexicon(languages: [.english], entries: [LexiconEntry(spoken: "heart emoji", written: "💜")]), "heart emoji", "💜")

// How dictated text meets the field.
for (character, want) in [("!", true), (")", true), ("\n", true), ("@", true), ("\u{202F}", true), ("(", false), ("ㅋ", false)] {
    if Lexicon.joinsToPrevious(Character(character)) != want {
        failed += 1
        print("FAIL joinsToPrevious \(character.debugDescription)")
    }
}
for (character, want) in [("(", true), ("@", true), (" ", true), ("\n", true), (")", false), ("요", false)] {
    if Lexicon.joinsToNext(Character(character)) != want {
        failed += 1
        print("FAIL joinsToNext \(character.debugDescription)")
    }
}

// An assistant's answer, pasted back.
let answer = """
    Here is your list -- copy it into Bilingual:

    ```
    쿠버네티스 -> Kubernetes
    - 깃헙 → GitHub
    2. `깃허브` => `GitHub`
    * "kates" -> "k8s"
    post gress -> Postgres
    Kates -> K8s
    a -> b -> c
    no separator here
     ->
    ```
    Let me know if you want more!
    """
let parsed = LexiconImport.parse(answer).map { "\($0.spoken)=\($0.written)" }
let wanted = ["쿠버네티스=Kubernetes", "깃헙=GitHub", "깃허브=GitHub", "post gress=Postgres", "Kates=K8s", "a=b -> c"]
if parsed != wanted {
    failed += 1
    print("FAIL parse → \(parsed), want \(wanted)")
}
if !LexiconImport.parse("nothing to see\n\n```\n```").isEmpty {
    failed += 1
    print("FAIL parse of no lines")
}
// The prompt's own examples come back as lines, and name the languages.
for pair in [[Language.korean, .english], [.spanish, .english]] {
    let prompt = LexiconImport.prompt(for: pair)
    let block = prompt.components(separatedBy: "```")
    let examples = block.count == 3 ? LexiconImport.parse(block[1]) : []
    if examples.count < 3 || !prompt.contains(pair[0].name) || !examples.contains(where: { $0.written == "🚀" }) {
        failed += 1
        print("FAIL prompt for \(pair)")
    }
}
check(bilingual, "Thanks heart emoji. See you.", "Thanks ❤️ See you.")
check(bilingual, "하트 이모지 마침표.", "❤️.")
check(bilingual, "heart emoji ...", "❤️ ...")
check(bilingual, "heart emoji...", "❤️...")
check(bilingual, "heart emoji .", "❤️")
check(bilingual, "Thanks 😊.", "Thanks 😊")
check(Lexicon(languages: [.english], changed: [heartID: blue]), "blue heart emoji.", "💙")
check(Lexicon(languages: [.english], entries: [LexiconEntry(spoken: "room", written: "Studio 3")]), "room.", "Studio 3.")
let emojiEntries = LexiconImport.parse("로켓 이모지 -> 🚀\ncoder emoji -> 👩🏽‍💻")
check(Lexicon(languages: [.korean, .english], entries: emojiEntries), "로켓이모지. coder emoji.", "🚀 👩🏽‍💻")
let pasted = Lexicon(languages: [.korean, .english], entries: LexiconImport.parse(answer))
check(pasted, "깃헙에 올린 post gress 설정", "GitHub에 올린 Postgres 설정")


// The wider list: Unicode's names, friendlier ones, flags, long names, Korean without spaces.
check(bilingual, "melting face emoji 녹는 얼굴 이모지 녹는얼굴이모지", "🫠 🫠 🫠")
check(bilingual, "face with tears of joy emoji", "😂")
check(bilingual, "South Korea flag emoji 대한민국 국기 이모지", "🇰🇷 🇰🇷")
check(bilingual, "smiling face with heart-eyes emoji smiling face with heart eyes emoji", "😍 😍")
check(Lexicon(languages: [.german]), "Rakete-Emoji Rakete Emoji", "🚀 🚀")
check(Lexicon(languages: [.japanese, .chinese]), "ロケットの絵文字 火箭表情", "🚀 🚀")
let rocketID = "en:rocket emoji"
check(Lexicon(languages: [.english], disabled: [rocketID]), "rocket emoji", "rocket emoji")
let lift = LexiconEntry(spoken: "lift off emoji", written: "🚀")
check(Lexicon(languages: [.english], changed: [rocketID: lift]), "rocket emoji lift off emoji.", "rocket emoji 🚀")

// Without emoji, and lines that go out and come back.
func expect(_ condition: Bool, _ label: String) {
    if !condition {
        failed += 1
        print("FAIL \(label)")
    }
}
let plain = Lexicon(languages: [.korean, .english], entries: mine, writesEmoji: false)
check(plain, "하트 이모지 heart emoji 쿠버네티스를 느낌표", "하트 이모지 heart emoji Kubernetes를!")
let moved = mine + [
    LexiconEntry(spoken: "인용", written: "\"quoted\""), LexiconEntry(spoken: "code", written: "`x`"),
    LexiconEntry(spoken: "화살표", written: "a -> b"), LexiconEntry(spoken: "따옴표", written: "\""),
]
let back = LexiconImport.parse(LexiconImport.lines(moved))
func flat(_ entries: [LexiconEntry]) -> [String] { entries.map { $0.spoken + "=" + $0.written } }
expect(flat(back) == flat(moved), "export and import: \(flat(back))")

// What a correction takes as the misheard word.
func parts(_ selected: String?, _ before: String?) -> [String]? {
    Correction(selected: selected, before: before).map { [$0.lead, $0.heard, $0.tail] }
}
expect(parts(nil, "오늘 쿠버네티스를, ") == ["", "쿠버네티스를", ", "], "the word before the cursor")
expect(parts("", "say (C++)") == ["(", "C++", ")"], "marks around it")
expect(parts("post gress ", "x") == ["", "post gress", " "], "a selection")
expect(parts("天気", nil) == ["", "天気", ""], "a selection without spaces")
for none in [nil, "", " ", "...", "one\n", "今日はいい天気"] { expect(parts(nil, none) == nil, "no word in \(none ?? "nil")") }
expect(parts("two\nlines", nil) == nil && parts(String(repeating: "a", count: 41), nil) == nil, "too much")
func line(_ heard: String, _ written: String) -> String? {
    Correction(selected: heard, before: nil)?.entry(writing: written).map { "\($0.spoken)=\($0.written)" }
}
expect(line("쿠버네티스를", "Kubernetes를") == "쿠버네티스=Kubernetes", "the particle is left out")
expect(line("쿠버네티스", " Kubernetes ") == "쿠버네티스=Kubernetes", "spaces are left out")
expect(line("나는", "너는") == "나는=너는", "a short word stays whole")
expect(line("same", "same") == nil && line("same", " ") == nil, "nothing corrected")

print(failed == 0 ? "dictionary: all passed" : "dictionary: \(failed) failed")
exit(failed == 0 ? 0 : 1)
