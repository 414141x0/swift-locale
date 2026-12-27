# ``LocaleKit``

Sorting, searching, numbers, dates and lists in 430 languages.

## Overview

Everything begins with a ``Locale``. Ask it for the text of one thing, and it knows how the language writes it:

```swift
let locale = Locale("de")
locale.text(1234.5, .currency("EUR"))                    // 1.234,50 €
locale.text(Day(2026, 12, 27), .long)                    // 27. Dezember 2026
locale.text(["Anna", "Ben", "Cem"])                      // Anna, Ben und Cem
locale.relative(2, .day)                                 // übermorgen
```

For many things, make what does the work once: a ``NumberFormatter``, a ``DateFormatter`` or a ``Collator``. They are values, cheap to copy and safe to share between threads.

A ``Day`` is a day without a time, a ``Time`` is a time without a day, and a ``Moment`` is both, as a clock on the wall shows them. None of them has a zone. A ``TimeZone`` turns seconds since 1970 into a moment and back.

## Topics

### Languages
- ``Locale``
- ``Calendar``

### Order
- ``Collator``
- ``CollationKey``
- ``Sections``

### Numbers
- ``NumberStyle``
- ``NumberFormatter``
- ``MeasurementUnit``

### Dates
- ``Day``
- ``Time``
- ``Moment``
- ``TimeZone``
- ``DateStyle``
- ``DateFormatter``
