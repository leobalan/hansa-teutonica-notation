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
- 12 hand-built engine scenarios for swaps, `+DP`, `+PW`, `+M2` swap, `B M3`,
  prestige 3/4, favour tiles and Develop markers; goldens in `test/scenarios/`.
- Income favour: new response step inside the Income action, `( s: ITt )`, `( s: ITm )` or `( s: IT- )`, for the holder of the `IT` tile; grammar, parser, writer, validator, inventory, scenario golden `income-favour` and tests (#1).
- Validator rejects a second purchase of a favour tile that is already held (the first buyer stays the holder); SPEC: a record with a missing `IT` response cannot be replayed exactly and must not be read as `IT-` (#1).
