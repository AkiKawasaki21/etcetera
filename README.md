# Etcetera

**Do it twice. Your Mac does the rest.**

[![Tests](https://github.com/AkiKawasaki21/etcetera/actions/workflows/tests.yml/badge.svg)](https://github.com/AkiKawasaki21/etcetera/actions/workflows/tests.yml)

Etcetera watches you copy details from a folder of documents into a spreadsheet. After the second row it works out
the pattern, previews the next row, and offers to finish. There is no prompt to write: press Tab for the next row, or
hold Tab for all of them.

![Two rows are typed by hand. The next invoice appears as a preview, its values fly into the sheet, and the rest of the 40 rows fill in, stopping at three odd invoices](docs/demo.gif)

> **Status: early demo.** It works in its own two windows, an invoice viewer and a small spreadsheet. It does not
> control other apps yet. That is the next step.

## Try it

Needs macOS 15 or later and Xcode 26 or later.

```sh
git clone https://github.com/AkiKawasaki21/etcetera.git
cd etcetera
./scripts/build_app.sh
open build/Etcetera.app
```

Put the client, number, date and total of the first two invoices in rows 1 and 2, in any format you like. Or press ⌘D
to have those two rows typed for you. Then:

| Key | What it does |
| --- | --- |
| Tab | Fill in the next row |
| Hold Tab | Fill in the rest, stopping at anything odd |
| Esc | Not now |
| ⌘Z | Undo, a whole hold at a time |

Three of the 40 sample invoices are odd on purpose: one is in euros, one has no date and one is a credit note.
**File › Open Folder** tries it on your own PDFs, as long as their text can be selected.

## How it works

Nothing is sent anywhere, and there is no language model. Etcetera learns a small program for each column:

1. **Search.** It lists every short program that turns the first document into the value you entered: where to look
   ("after *Total due*", "the line below *Bill to*"), what to cut out, and how to rewrite it (`January 9, 2026` as
   `2026-01-09`).
2. **Filter.** Programs that don't also explain the second row are dropped.
3. **Rank.** What is left is ordered by how natural it is. A label beats "the ninth line".
4. **Doubt.** The close runners-up get a say. If they disagree on a document, or the value looks unlike the examples
   (another currency, a minus sign, a missing label), Etcetera stops and asks.

The rule it settled on is shown under each column. If you correct a cell, that becomes another example.

| Part | What is in it |
| --- | --- |
| `Sources/EtceteraCore` | The learning engine. Plain Swift, no UI |
| `Sources/EtceteraApp` | The two demo windows, the ghost overlay and the keyboard |
| `Sources/EtceteraBench`, `Bench` | The benchmark |
| `scripts` | Builds the app, draws the icon, makes the sample invoices |

## Benchmark

16 made-up office tasks with 20 documents each, from till receipts to timesheets. Etcetera gets two rows and fills in
the other 18. The tasks were written by an AI agent that could not see the engine. Eight were used while improving
it; the other eight were only used to measure.

| | Used while improving | Held out |
| --- | --- | --- |
| Ordinary cells filled in correctly without asking | 99.8% | **86.6%** |
| Cells filled in without asking that were wrong | 0 of 571 | **1 of 493** |
| Odd cells it stopped to ask about | 22 of 27 | **26 of 27** |

Most of the held-out gap is caution: it asked about cells it had right. Reading 20 documents and learning from them
takes about 40 ms on an M4.

```sh
swift run -c release etcetera-bench Bench/heldout
```

## Limits

- It doesn't work in Finder, Preview or Numbers yet. The overlay and the engine only need text and screen positions,
  so other apps can be connected through macOS accessibility.
- The benchmark is synthetic. Real folders will be messier.
- It reads layout, not meaning: it won't notice that an invoice says "cancelled" at the top.
- Scanned PDFs without text don't work.

## Tests

```sh
swift test
```

The picture at the top is made from the app's own views with `./scripts/make_demo_gif.sh`.

## Credits

Inspired by [Skyfall](https://github.com/PycKamil/skyfall), a local computer-use agent for the Mac. No code is shared.

Made by [Aleksa Vujosevic](https://aleksav.tech). More of his apps are in the [corner store](https://aleksav.tech/apps).

[MIT license](LICENSE)
