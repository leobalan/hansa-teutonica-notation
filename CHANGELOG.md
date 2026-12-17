# Changelog

## 0.2.0-draft (unreleased)

- Add optional `GameId` and `Checksum` headers. Exporters should write both;
  handwritten records may omit either. Add canonical SHA-256 verification,
  test vectors, and an explicit `stamp` command for exporters.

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
- Narrow the Place Two grammar (#25): only Britannia's `+PW` accepts a board
  source (`<SRC`); East's `+P2` uses pieces from the claimed route.
- 14 hand-built engine scenarios for swaps, `+DP`, `+PW`, `+M2` swap, `B M3`,
  prestige 3/4, favour tiles and Develop markers; goldens in `test/scenarios/`.
- SPEC §3.3: an office claim always targets the leftmost vacant office, no skipping; inventory rules
  question 6 (bare `C ROUTE`) marked resolved (#5).
- Validator: `Markers` must hold exactly one each of `EXg`, `APg`, `M3g` (any arrangement); the East merchant-only test used three `EXg` and now uses a valid trio (#7).
- Validator rejects a missing or unknown `BoardVersion` and a missing `Modules` (`-` stays valid); `BoardRegistry` holds several versions per board id and `resolve(id, version)` picks the exact pair for records and HTN-POS; regression test with a second board version built at run time (#2).
- HTN-POS field 8: each additional office now carries an origin letter, `x` (Additional Post, placed left) or `g` (Green City marker, placed right), so left-to-right order and city control follow from the position alone (SPEC 4.2); `Position.officeLine`/`controller`; standalone green-city round-trip test (#3).
- Optional `[Position "<HTN-POS>"]` header: a record can start from a position instead of the standard setup (SPEC 3.5); canonical header order, `GameRecord.startPosition`, validator checks of the position and of turn/seat continuity, tests.
- Income favour: new response step inside the Income action, `( s: ITt )`, `( s: ITm )` or `( s: IT- )`, for the holder of the `IT` tile; grammar, parser, writer, validator, inventory, scenario golden `income-favour` and tests (#1).
- Validator rejects a second purchase of a favour tile that is already held (the first buyer stays the holder); SPEC: a record with a missing `IT` response cannot be replayed exactly and must not be read as `IT-` (#1).
- Scenario goldens `favour-two-tiles` (one seat buys two favour tiles on separate turns) and `displace-supply-then-board` (a displacement response that switches from personal supply to a board-sourced extra piece), with pinned-token tests (#4).
- The two #4 scenarios now start from a checked-in `[Position]` and have an expected ending position (`*.end.pos`); `test/scenarios/README.md` says what CI checks and what was verified outside this repository (#4).
