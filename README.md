# Hansa Teutonica Notation (HTN)

A plain-text format for recording games of *Hansa Teutonica* (base game, East and Britannia
expansions), in the spirit of PGN for chess, plus a one-line position string (HTN-POS).

```htn
[Spec "0.1.0-draft"]
[Board "HT-BASE-3"]
[BoardVersion "1"]
[Players "3"]
[Modules "-"]
[StartSeat "3"]
[Markers "BRE-OSN=EXg GOS-HIL=APg LUN-PER=M3g"]

1. 3: Pt GOT-QUE.1 Pt GOT-QUE.2
2. 1: Pt GOT-QUE.3 Dt GOT-QUE.1 -t (3: Rt GOS-QUE.1 At GOS-QUE.2)
```

**Status: 0.1.0-draft.** Not reviewed by a maintainer yet; see [REVIEW.md](REVIEW.md).

Exporters should write a stable `GameId` and a `Checksum`. Both are optional
for handwritten records like the example above. See [SPEC.md](SPEC.md#36-game-identity-and-checksum).

| What | Where |
|---|---|
| Specification | [SPEC.md](SPEC.md), grammar in [grammar.abnf](grammar.abnf) |
| What a game record has to capture | [docs/inventory.md](docs/inventory.md) |
| Board data (5 boards) and schema | [boards/](boards) |
| Complete example games, one per board | [docs/examples/](docs/examples) |
| Dart reference package | `lib/`, `bin/htn.dart` |
| Record sizes | [docs/size-report.md](docs/size-report.md) |

## Using the package

```bash
dart pub get
dart run bin/htn.dart validate docs/examples/HT-BASE-3.htn
dart run bin/htn.dart format   my-game.htn            # canonical form to stdout
dart run bin/htn.dart stats    docs/examples/HT-EAST.htn
dart run bin/htn.dart stamp    my-game.htn --game-id example:abc123
dart test
```

Commands: `parse`, `format [--keep-comments] [--write]`, `validate [--boards DIR]`, `stats`, `pos`,
and `stamp --game-id SOURCE:ID` (writes a checksummed export to stdout).
Library entry point: `package:htn/htn.dart` (`parseRecord`, `writeRecord`, `validateRecord`,
`BoardRegistry`, `Position`, `stampRecord`, `recordChecksum`).

## How it was checked

During development every record format was checked against a separate, unpublished implementation of
the rules: AI-vs-AI games and hand-built scenarios were converted to HTN, re-parsed, and replayed from
the text alone to the same game state. The example games in `docs/examples/`, the corpus in
`test/corpus/` and the scenario records in `test/scenarios/` come from that process. This repository
contains only the format, the board data and the reference package; `dart test` needs nothing else.

## Licences

Code: MIT ([LICENSE](LICENSE)). Specification, grammar, docs and board file format: CC BY 4.0
([SPEC-LICENSE](SPEC-LICENSE)). Board data files (`boards/HT-*.json`): a narrower licence that allows
use only for reading, writing and displaying HTN records ([boards/LICENSE](boards/LICENSE)).
Hansa Teutonica is a game by Andreas Steding; the notation contains no rulebook text or artwork.
