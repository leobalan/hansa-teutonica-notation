# Changelog

## 0.1.0-draft (unreleased)

First draft of the notation.

- Phase 0: `docs/inventory.md` (choice points, randomness, per-board facts, rules questions).
- Phase 1: `SPEC.md`, `grammar.abnf`, five board files and `boards/schema.json`.
- Phase 2: Dart package `htn` (parser, canonical writer, HTN-POS, board loader, structural validator,
  CLI), unit and golden tests, checks against a reference engine (kept outside this repository), size report,
  CI workflow.
- Licensing: board data files (`boards/HT-*.json`) moved from CC BY 4.0 to a narrower draft licence
  (`boards/LICENSE`, HTN use only); spec, docs and board schema stay CC BY 4.0.

### Review fixes

- SPEC §4 position example is now a real position; `Position.decode` rejects non-alphabetical route
  ids and `validatePosition` rejects unknown boards, routes, spaces, cities and offices.
- Fixed all non-canonical route ids in SPEC, README and docs; `test/docs_examples_test.dart` validates
  every example in the prose.
- Parser accepts `<SRC` in `+PW`/`+P2` placements.
- 14 hand-built engine scenarios for swaps, `+DP`, `+PW`, `+M2` swap, `B M3`,
  prestige 3/4, favour tiles and Develop markers; goldens in `test/scenarios/`.
- Scenario goldens `favour-two-tiles` (one seat buys two favour tiles on separate turns) and `displace-supply-then-board` (a displacement response that switches from personal supply to a board-sourced extra piece), with pinned-token tests (#4).
- Optional `[Position "<HTN-POS>"]` header: a record can start from a position instead of the standard setup (SPEC 3.5); canonical header order, `GameRecord.startPosition`, validator checks of the position and of turn/seat continuity, tests.
- The two #4 scenarios now start from a checked-in `[Position]` and have an expected ending position (`*.end.pos`); `test/scenarios/README.md` says what CI checks and what was verified outside this repository (#4).
