# Review notes for the maintainer

Everything is `0.1.0-draft`, committed locally on `main`, nothing pushed.

## 1. Design in one page

* Two layers: a **record** (headers + one line per turn) and a one-line **position string** (HTN-POS).
* **Transcript, not rules**: tokens say what was chosen; legality is not part of the format.
* **Context-free tokens**: absolute addressing (`ROUTE.n`, `CITY#n`), no SAN-style disambiguation.
* **Outcomes, not seeds**: random events are recorded as what happened (`Markers`, `StartSeat`,
  `Missions`, `Favours` headers; `=KIND` for each silver draw).
* **Derivable omitted, every choice written, even forced ones.**
* **Boards are published, versioned data** (`boards/`), five boards, JSON-schema validated.
* **Seats 1-5**; colours are an optional header.

Details and rationale: `SPEC.md` (sections 3, 4, 7). What a record has to capture: `docs/inventory.md`.

## 2. Decisions to confirm

| Decision | Current choice | Where |
|---|---|---|
| Move tokens | `I P D M C B F ( ) *`; `t`/`m`; `>` `<>` steps; `=KIND` draws; `+CODE` permanent markers; `A-` decline | SPEC 3.3 |
| Response placement | a `( s: ... )` group inside the displacing turn, right after the `D` | SPEC 3.3, 7.8 |
| Forced choices written | yes (e.g. the mandatory `R` step of a response) | SPEC 3.3.1 |
| City codes | 3 letters from the reference engine's data; **81 codes across five boards**, Lübeck = `LUB`, no collisions; names in the board files come from that data and lack some diacritics (Gottingen, Osnabruck) | `boards/*.json` |
| Space numbering | from the end city whose code sorts first | SPEC 2.1 |
| Office slot omitted | always the leftmost vacant; base for `>>` = leftmost occupied (both are engine rules) | SPEC 3.3 |
| `Markers` header required | the three starting gold markers per board | SPEC 3.2 |
| `Ruleset` value `HTBB-1` | invented label for "rules as the reference engine implements them" | SPEC 3.2 |
| Board ids | `HT-BASE-3`, `HT-BASE-45`, `HT-EAST`, `HT-BRIT-3`, `HT-BRIT-45` | SPEC 2 |
| Name | "Hansa Teutonica Notation (HTN)", position string "HTN-POS", file extension `.htn` | - |
| Licences | code MIT; spec, docs and board schema CC BY 4.0; board data files a narrower draft licence (HTN use only, no playable implementations) | `LICENSE`, `SPEC-LICENSE`, `boards/LICENSE` |
| HTN-POS layout | 17 fields; pending sub-step codes `D M K T W` are my own design | SPEC 4 |
| Seat `0` in HTN-POS when the game is over | the engine has no current player then | SPEC 4 |

## 3. Open rules questions

Eight engine-versus-rulebook questions are listed in `docs/inventory.md` section 4. The ones that could
change the format: (1) 2-player support, (5) Mission Cards on expansion boards, (6) bare route action
(`C ROUTE` with no reward), (3)/(4) engine-picked source pieces for extra displacement / Place-two-in-
Wales-or-Scotland. Page numbers are mostly missing and need to be added from the rulebook.

## 4. Known gaps

* **Coverage of rare tokens.** The AI never plays Move swaps (`<>`), `+DP`, `+PW`, `+M2` swaps,
  `B M3`, favour tiles DA/DC/AS, prestige 3/4 or `B A3s`/`DV` with abilities other than P, so the
  self-play corpus never reached them. They are now covered by 14 hand-built scenarios run against the
  reference engine (not part of this repository): the engine performs the move, it is converted to HTN, parsed, replayed on a fresh engine and the final state compared.
  All 14 pass. Canonical outputs are in `test/scenarios/` and have golden tests. The scenarios found
  one notation bug (parser rejected `<SRC` in `+PW` args), now fixed. Not covered:
  * `+PW` with a board-sourced piece (`<SRC`): parser and writer are unit-tested only.
    In the reference engine the three-space CAL-SOU claim returns at least two
    pieces to stock even if one goes into an office. That supplies both placements
    before the board fallback can be reached. The notation retains the fallback
    described in the Big Box rules (p. 13).
    East's `+P2` instead uses pieces from the claimed route and does not accept `<SRC`.
  * Additional offices (`CITY#aN`) never appear in finished-game text; covered by HTN-POS only.
  * HTN-POS pending codes `K`, `T`, `W` have no example in the docs and no scenario.
* **Income favour (`IT`).** The format now records the holder's choice (`ITt`, `ITm`, `IT-`; SPEC 3.3).
  The reference engine does not yet offer merchant or decline: it always gives the holder one trader, with no choice.
  Only the trader case can therefore come from an engine-produced transcript (`test/scenarios/income-favour.htn`);
  merchant and decline are covered by parser and validator tests only. The three EF corpus records that contain
  `F IT` predate the token and have no responses after later Incomes, so the validator reports warnings for
  them; they were not regenerated.
* **Documentation examples** are machine-checked (`test/docs_examples_test.dart`): every `htn` and
  `htn-pos` block in the prose must be valid on a real board, and route and office ids must be
  canonical and exist.
* **Module coverage.** MC and EF barely change the AI's play, so MC/EF games mostly differ from the
  no-module game of the same seed only in scoring.
* **ABNF** is hand-checked against the parser, not machine-verified.
* **Legality** is not validated (by design); only the external check against the reference engine covers it.
* **Rulebook references** are largely missing from `docs/inventory.md`.
* **Position strings** are checked for encode/decode only, not re-validated against a second
  implementation.
* **Timing/clock, Result, names** headers are free text with no structure yet.
* **2-player games** are not supported (engine does not support them).

## 5. How the notation was checked

Records were checked against a separate, unpublished rules engine: AI self-play across all 24 board x
player-count x module combinations, 14 hand-built scenarios for rare moves, and one real game rebuilt
from its stored log. Each record was written as HTN, parsed, and replayed from the text alone to the
same state. That tooling is kept outside this repository.

Package tests (no engine needed): `dart pub get && dart test` at the repository root.

## 6. Check results so far

About 40 self-play games (all 24 combinations) and all 12 scenarios pass with zero mismatches, and the
real game replays to its stored final state. **Pending:** the full 1000-game run; until then
`docs/size-report.md` is preliminary.

## 7. Before any public release

The maintainer holds the digital licence for Hansa Teutonica from Pegasus Spiele, so no permission is
needed to publish the notation itself: the spec, grammar and format are original and use no rulebook
text or artwork. The board data files (`boards/HT-*.json`) do encode the design of the licensed boards.
They therefore carry a narrower draft licence (`boards/LICENSE`) that allows use only for HTN tooling.
Before going public, confirm that the Pegasus licence lets that data be passed on to third parties on
those terms, and have the wording of `boards/LICENSE` checked.
