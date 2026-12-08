# Scenario records

Each `*.htn` file here is the transcript of one hand-arranged situation, written for a move that
ordinary games rarely reach. Their movetext came from a separate, unpublished reference engine.

`favour-two-tiles` and `displace-supply-then-board` are self-contained: the record carries its starting
state in a `[Position]` header, and `<name>.end.pos` holds the expected position afterwards. For the
displacement, that is the position right after the response, with turn 1 still open (one action taken);
for the favour tiles it is the start of turn 35.

## What CI checks

The package has no rules engine, so **CI does not compute an end position from the moves.** It checks
(in `test/golden_test.dart`) that both positions decode, re-encode byte for byte and are valid on the
board, that the record validates, and that the movetext accounts for the differences between the two
positions: markers held then spent and tiles changing owner; the emptied source, the filled
destinations, the untouched other spaces and the action count.

## What was checked outside this repository

Both movetexts were performed on the reference engine from a hand-arranged state, converted to HTN,
parsed, replayed on a fresh engine and compared.

| Fact | Checked against the reference engine |
|---|---|
| `favour-two-tiles.end.pos` | the original fixture was engine output; marker inventory and supply were corrected by hand and the revised fixture was not replayed against that engine |
| displacement: emptied source, the three destinations, displacing piece, one action taken | yes |
| displacement: the rest of `displace-supply-then-board.end.pos` (supply counts, other fields) | **no**, written by hand from the rules |
| the starting `[Position]` of both records | **no**, written by hand from the arranged setup |

## Reproducing the check

With any rules engine: load the `[Position]`, apply the movetext, export HTN-POS at the point described
above and compare it byte for byte with the `.end.pos` file. The reference engine used here is not
published, so outside readers cannot rerun that particular check.
