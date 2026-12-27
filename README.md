# swift-locale

Sorting, searching, numbers, dates and lists in 430 languages, in memory-safe Swift. It works in Embedded Swift, needs nothing else, not even Foundation, and carries its data with it.

```swift
import LocaleKit

let locale = Locale("de")

names.sorted(in: locale)                                              // Offenbach, öffnen, Öl
locale.text(1234.5, .currency("EUR"))                                 // 1.234,50 €
locale.text(1_234_567, .compact)                                      // 1,2 Mio.
locale.text(5, .unit(.kilometer, .wide))                              // 5 Kilometer
locale.text(Day(2026, 12, 27), .full)                                 // Sonntag, 27. Dezember 2026
locale.text(moment, .dateTime.weekday().hour().minute())              // So, 18:05
locale.text(Day(2026, 11, 27), to: Day(2026, 12, 3), .long)           // 27. November – 3. Dezember 2026
locale.relative(2, .day)                                              // übermorgen
locale.text(["Anna", "Ben", "Cem"])                                   // Anna, Ben und Cem
locale.plural(3)                                                      // .other
```

| | |
|---|---|
| **Order** | `Collator`: 148 orders, among them phone books, strokes and Zhuyin; by letters only, with accents or with everything; numbers by what they are worth; keys to keep |
| **Long lists** | `Sections`: the letters beside a list and what belongs to them, also for Chinese by Pinyin or strokes |
| **Search** | `range(of:in:)` finds "strasse" in "Hauptstraße" and "resume" in "Résumé", but not "a" in Swedish "å" |
| **Numbers** | decimals, percent, money, 1.2K or 1.2 million, 36 units; native digits; and reading what somebody typed |
| **Dates** | four lengths, or the parts that you want in the order of the language; spans, "yesterday", "in 3 weeks", durations |
| **Calendars** | Gregorian, Buddhist, Japanese, Taiwan's, Persian, two Islamic ones, Hebrew, Indian, Coptic, Ethiopic, Chinese and Korean |
| **Places** | time zones from the files of the time zone database, first day of the week, weekends, money, usual hours and calendar |
| **Words** | plural forms and ordinals, lists, quotation marks, names of languages |

## How right it is

It is checked with the tests that Unicode publishes for CLDR 49.

| | right |
|---|---|
| Order of texts, two files | all of 210,156 |
| Numbers | 7104 of 7140; the others are −0, which is written as 0 here |
| Patterns of dates | 19,327 of 19,525; most others are hours in Indian languages, where Unicode's data says "in the morning" and its test says AM |

Dates in twelve calendars and seven time zones are compared with those of the system over 200 years. A sample of all of this is part of the tests.

## How fast it is

One core of an M4 Pro, with 100,000 words, against the ICU that comes with macOS:

| | LocaleKit | ICU |
|---|---|---|
| Sort English | 24 ms | 92 ms |
| Sort Russian | 34 ms | 161 ms |
| Sort Japanese | 24 ms | 134 ms |
| Sort Chinese | 21 ms | 141 ms |
| Compare two texts, English / Chinese / Korean | 13 / 16 / 12 ns | 11 / 39 / 47 ns |
| …Russian / Hindi / Arabic | 69 / 79 / 216 ns | 42 / 61 / 55 ns |

And against Foundation: a date takes 0.2 µs instead of 0.9, a number 0.2 µs instead of 0.3. The first use of a language takes a tenth of a millisecond.

The data is 2.1 MB: 1.2 for what languages say and 0.9 for their orders. Each language only has what its parent says differently, and is only looked at when somebody asks for it.

## What it doesn't do

- Names of time zones. It writes GMT+1.
- Numbers in words.
- Where lines and words end. That belongs to fonts and text.

## Days without a time

A birthday isn't a point in time, so there is a `Day` that is only a day. `Time` is a time on the clock, `Moment` both. A `TimeZone` turns seconds since 1970 into a moment and back:

```swift
let zone = TimeZone(file: bytes.span)!                   // such as /usr/share/zoneinfo/Europe/Berlin
locale.text(at: seconds, in: zone, .medium.time(.short))
```

## Use it

```swift
.package(url: "https://github.com/414141x0/swift-locale", from: "0.1.0")
```

Swift 6.4. `Tools/audit.sh` compiles it as Embedded Swift with strict memory safety and shows that nothing in it is unsafe. `Tools/collation.py` and `Tools/locales.py` make the tables from Unicode's files.

MIT. The data is from Unicode, see [NOTICE](NOTICE).
