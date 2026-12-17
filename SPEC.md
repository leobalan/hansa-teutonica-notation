# Hansa Teutonica Notation (HTN) - specification

**Version 0.1.0-draft.** Licensed CC BY 4.0 (see `SPEC-LICENSE`); the board data files have their own,
narrower licence (`boards/LICENSE`). Reference implementation: the Dart
package in this repository (MIT). Normative grammar: [`grammar.abnf`](grammar.abnf). Board data:
[`boards/`](boards). The key words MUST, SHOULD, MAY are used as in RFC 2119.

HTN is a plain-text format for recording a game of Hansa Teutonica move by move, in the spirit of PGN
for chess. It has two layers:

* a **record** (section 3): headers plus *movetext*, one line per turn - the whole game;
* a **position string** (section 4, "HTN-POS"): one line that captures the *public* state at one
  instant, for puzzles, tests and "resume from here".

Status: draft. Nothing here is final until the maintainer has reviewed `REVIEW.md`.

## 1. Scope and conformance

HTN records **what the players chose**, not what the rules allow. A record is a transcript.

Out of scope: rules text, board art, rating or clock formats, hidden-information protocols, AI
analysis, and Hansa Teutonica variants other than the five boards in section 2.

Two conformance levels:

* **Reader.** Parses any text matching `grammar.abnf`, reports the first syntax error with line and
  column, preserves the information in headers and items, and ignores header tags it does not know.
  The reference reader supports `0.1.0-draft` and `0.2.0-draft` without warning. Other 0.x
  versions produce a warning. A reader MUST reject unsupported major versions such as `1.0`.
* **Validator.** A reader that also loads the board named by `Board`/`BoardVersion` and checks the
  record *structurally*: headers consistent with the board, seat rotation, every route, space, office
  and city exists, merchant-only spaces, module gating, board-specific tokens (permanent markers,
  prestige, upgrade tiles), and local consistency of draws and marker placements. A validator does
  **not** check that moves are *legal* (that needs a rules engine; see section 7.2).

A **writer** MUST emit the canonical form (3.4). The reference package's `format` command is the
canonicaliser.

## 2. Board registry

Boards are published, versioned data files in `boards/`, validated by `boards/schema.json`
(JSON Schema 2020-12 vocabulary; the reference package ships a small validator for the subset used).

| Id | Board | Players |
|---|---|---|
| `HT-BASE-3` | Base game, 3-player side | 3 |
| `HT-BASE-45` | Base game, 4-5-player side | 4, 5 |
| `HT-EAST` | East expansion | 3, 4, 5 |
| `HT-BRIT-3` | Britannia, 3-player side | 3 |
| `HT-BRIT-45` | Britannia, 4-5-player side | 4, 5 |

A board file contains: `id`, integer `version`, `name`, `playerCounts`, `cities` (3-letter `code`,
`name`, ordered `offices` each with piece `t|m`, required `privilege` and optional `vp`; flags `green`
and `prestige`; optional `country`), `routes` (`id` = `AAA-BBB` with the codes in alphabetical order,
`spaces`, optional `merchantOnly` space numbers, `country`, `permanentMarker`), `abilityTracks`,
`upgradeTiles` (ability and city), `prestige` (city and levels), `eastWest` (the two end cities and
the awards), `endCities` (completed cities that end the game), `startMarkerRoutes`, and on Britannia
`countryPermission`.

### 2.1 Addressing

* **City**: three upper-case letters, assigned by this registry (`LUB` Lübeck, `HAM` Hamburg). Codes
  are unique within a board. Mapping of the 81 codes is in the board files.
* **Route**: both end-city codes, alphabetical, joined by `-` (`HAM-LUB`). Direction carries no
  meaning. No two routes on any published board join the same pair of cities.
* **Space** (a place on a route for one piece): `ROUTE.n`, `n` counted from 1 starting at the end
  city whose code sorts **first** (`HAM-LUB.1` is the space next to Hamburg).
* **Office** (a trading-post slot in a city): `CITY#n`, `n` counted from 1 in the board file's office
  order (left to right on the board); `CITY#a1`, `CITY#a2`... are the additional offices created with
  an Additional Post marker, numbered in creation order.
* **Pieces**: `t` trader (cube), `m` merchant (disk).
* **Abilities**: `A` actions, `P` privilege, `B` bank, `K` city keys, `L` book of knowledge.
* **Markers**: kind + colour, e.g. `EXg`. Kinds: `EX` exchange, `M3` move three, `AP` additional post,
  `DV` develop, `A3` +3 actions, `A4` +4 actions. Colour `g` gold, `s` silver.
* **Permanent markers** (maritime routes on East and Britannia): `M2` move two, `DP` develop
  privilege, `P2` place two, `GC` establish a green-city post, `PW` place two in Wales or Scotland.

A board id plus `BoardVersion` pins every code in a record. Editing a published board file MUST
bump `version`; old versions stay available. A validator resolves the exact `(Board, BoardVersion)`
pair of a record, or of the `ID@VERSION` field of an HTN-POS position, and MUST reject a missing or
unknown version; it never falls back to a newer revision. Several versions of one board id can be
installed side by side.

## 3. Record format

### 3.1 Overview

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

Text is UTF-8; line breaks are LF (CR is tolerated on input). Headers come first, then a blank line,
then turns.

### 3.2 Headers

`[Tag "value"]`, one per line in canonical form; `"` and `\` inside values are escaped with `\`. A tag
MUST NOT appear twice. Unknown tags MUST be preserved by writers and ignored by readers.

| Tag | Required | Meaning |
|---|---|---|
| `Spec` | yes | HTN version of the record, e.g. `0.1.0-draft` |
| `Board` | yes | board id (section 2) |
| `BoardVersion` | yes | board file version the record was written against |
| `Players` | yes | number of seats, 3-5 |
| `Modules` | yes | `-` for none, or `MC`, `EF`, `MC+EF` (Mission Cards, Emperor's Favour); the tag may not be omitted |
| `Ruleset` | no | rules edition; the reference corpus uses `HTBB-1` (the rules as the reference engine implements them) |
| `StartSeat` | no (default 1) | seat that takes turn 1 |
| `Markers` | yes, unless `Position` | the starting gold markers: `ROUTE=KINDg` entries, space separated, sorted; standard setup holds exactly one each of `EXg`, `APg` and `M3g`, in any arrangement over the three tavern routes (the validator checks this) |
| `Missions` | with MC | `seat=Mn` entries (card `n`), sorted by seat |
| `Favours` | with EF | the initial display, in display order, one tile per seat |
| `Position` | no | an HTN-POS string (section 4) the record starts from, instead of the standard setup (3.5) |
| `Event`, `Site`, `Date`, `Seat1`..`Seat5`, `Colours`, `Clock`, `Result` | no | free text; names, colours, time controls, result |
| `GameId` | no | stable exporter-assigned game identifier (3.6) |
| `Checksum` | no | SHA-256 of the canonical record (3.6) |

Players are **seats 1-5**. Seat colours are an optional header (`Colours "1=red 2=blue"`), never part
of movetext, so a record is independent of how a table happened to seat people.

Turn order is fixed: turn `n` belongs to seat `((StartSeat - 1 + n - 1) mod Players) + 1`. (The
validator checks it. A record with `Position` continues from that position instead, see 3.5.)

### 3.3 Movetext

One **turn** per line:

```
TURN. SEAT: item item item ...
```

`TURN` counts from 1 (or from the turn of the `Position` header) without gaps. Items appear in the order they were played. A turn with no items
is a turn where the player did nothing and ended it. Ending a turn is **implicit**: it ends where the
next turn header begins.

Whitespace between tokens is any run of blanks; line breaks inside a turn are allowed on input.
Comments are `{...}` (no `}` inside) or `;` to end of line. Annotations `! ? !! ?? !? ?!` may be
appended to an item. Both are discarded by the canonical form (the commentary variant keeps them as
`{...}`/glyphs).

#### Items

| Token | Meaning | Notes |
|---|---|---|
| `I`, `I3t`, `I2t1m` | **Income**: take that many traders/merchants from general stock | `I` alone = took nothing (none available). Canonical order: traders then merchants |
| `Pt SPACE`, `Pm SPACE` | **Place** a trader/merchant from supply onto an empty space | |
| `Dt SPACE -p` | **Displace**: put own piece (`t`/`m`) on an opposing piece's space, paying `p` (`t`, `tm`...) from supply as extra cost | the displaced piece's owner answers next, see Response |
| `( s: ... )` | **Response** by seat `s` (never the active seat) right after a `D` | steps below |
| `( s: ITt )`, `( s: ITm )`, `( s: IT- )` | **Income favour response** by seat `s`, the holder of the Income favour tile (`IT`), right after another seat's `I...` | see below |
| `M STEP STEP...` | **Move** own pieces; one action | `FROM>TO` moves a piece to an empty space, `FROM<>TO` swaps two pieces |
| `C ROUTE [reward] [=KIND] [+PERM]` | **Create trade route**: cash in a route fully occupied by the active seat | reward, draw and permanent in this order |
| `B MARKER[args]` | **Use a held bonus marker** | see below |
| `F TILE[M1,M2]` | **Acquire an Emperor's Favour tile** by handing in two markers; ends the turn (EF only) | markers sorted |
| `*ROUTE` | **Place** a drawn bonus marker next to a route (end of turn) | one per draw, in recorded draw order |

Route rewards: `>CITY` the leftmost vacant office of that end city; `>>CITY:p:c` an extra office in
that end city using piece `p` and an Additional Post marker of colour `c`; `^X@CITY` take the ability
upgrade tile for ability `X` in that end city; `$N` take prestige level `N` (prestige city only). The
**office slot is not written**: it is always the leftmost vacant office of that city, with no
skipping. If the player cannot use that office (privilege too low, or the wrong piece type), they
cannot take an office in that city at all; a later vacant office is never a substitute. The base office of `>>` is the leftmost occupied one. `=KIND` is the silver marker
drawn from the hidden pile because the route carried a marker; the marker claimed from the board is
visible in the position and is not repeated.

Write the end-of-turn `*ROUTE` entries in the order of the recorded draws: the first entry is
the destination of the first `=KIND` draw, the second is the destination of the second draw,
and so on. This is a recording convention, not a rule about the physical order of placement.
A validator expects every pending draw to have a placement before the next turn begins.
The last turn of a live record may still have replacements waiting.
For example, in this [three-draw turn excerpt](test/scenarios/three-replacement-markers.htn),
the player draws `A3`, `DV`, and `EX`, in that order. The entries
`*HAM-LUB *DOR-DUI *ARN-DUI` put the new +3 Actions marker on Hamburg–Lübeck, Develop Ability
on Dortmund–Duisburg, and Exchange Trading Posts on Arnhem–Duisburg.

Permanent markers: `+M2[STEP...]` move any two (steps as in `M`); `+DP` develop privilege;
`+GC[CITY:p]` establish a post in a green city. **Absence of `+` means the marker was
declined or the route has none.** The two Place Two effects have different sources:

* East: `+P2[p@SPACE,p@SPACE]` uses pieces from the claimed route instead of returning them
  to general stock. Never write `<SRC` (Big Box, p. 11).
* Britannia: `+PW[p@SPACE,...]` places pieces in Wales and/or Scotland. Take them from
  general stock, then personal supply if stock is empty. Only when both are empty, lift
  an own piece from the board and append `<SRC` to its destination (Big Box, p. 13).

**Britannia country checks** (Big Box, pp. 12–13). Use the country of each **route**,
not the cities at its ends. Scotland is present only on the 4–5 player board.

* Ordinary `M` needs no permission. A piece in England (white) stays in England.
  A piece in Wales (brown) may stay in Wales or move to England. A piece in Scotland
  (blue) may stay in Scotland or move to England. Neither may move to the other.
  Both directions of a swap must be legal.
* Move Three (`B M3`) and permanent Move Two (`+M2`) keep **each piece** in its
  original country, even when exchanging positions. Moving from Wales or Scotland
  to England is not an option for these markers.
* Replacement markers (`*ROUTE`) cannot go on Welsh or Scottish routes or on routes
  with a permanent marker. England alone is not sufficient: the usual placement
  rules still apply.

Bonus markers: `B A3s`, `B A4g` (+3/+4 actions); `B DVs[K]` develop ability `K`; `B EXg[HAM#1,HAM#2]`
exchange the pieces in two offices of one city; `B M3s[-SPACE,+SPACE<SPACE,...]` move three: `-S`
lifts an opposing piece from space `S`, `+S<O` puts down a held piece on `S` (it came from `O`);
`B APg` is never written - Additional Post is spent by the `>>` reward.

Exchange swaps two adjacent established trading posts in the same city. The player must own
at least one of them; piece shape and privilege do not matter. A post created with Additional
Trading Post cannot be exchanged (Big Box, p. 8). Ownership and the origin of an additional
post in a green city require replay. Move Three lifts at most three opponents' pieces (p. 9);
each drop names a still-held source. A live record may end mid-marker, but all pieces must
be placed before another gameplay item or turn.

Response steps: `Rp SPACE` places the displaced piece (mandatory, so it is always present once
the engine asked for it - even when it was forced); `Ap SPACE[<SRC]` places an additional piece
(optionally lifted from `SRC` when no stock remains); `A-` declines the remaining additional
placements.

Income favour (EF only): when another seat takes Income, the holder of the Income favour tile `IT` MAY
take one extra trader or merchant, or decline. This is a choice the Income token cannot imply, so it is
written inside the Income action, directly after the `I...` token, as a response group with a single
step: `ITt` takes a trader, `ITm` a merchant, `IT-` declines. For example `2. 2: I3t (1: ITt)`: seat 2
takes three traders and seat 1, holding `IT`, takes a trader. The group reuses the response syntax
because it is the same thing: another seat answering the active seat's action. The step names are
distinct from `R`/`A`, so the two kinds of group cannot be confused. Rules: the group is allowed only
with module EF, only for a seat that bought `IT` on an earlier turn (`F IT[...]`), never for the active
seat, and only directly after an `I...` that took something; if several seats ever held the tile their
groups follow in turn order after the active seat. Following the principle "every choice is written", a
holder's group is written every time, including `IT-`; a validator warns when it is missing (the choice
cannot be inferred). The stock effect (the piece comes from general stock) is derived, not written.
Favour tiles are unique: a validator rejects a second `F` for a tile that a seat already holds, and the
first buyer remains its holder.
The initial display lists distinct tiles. A purchase must take a tile from
the available display and be the only gameplay item of its turn. The
validator warns about play after a purchase so existing legacy transcripts
remain readable; such a continuation is not legal under the Big Box rules.

A record with a missing Income favour response (a validator warning, not an error, so that records made
before this token still load) is **incomplete**: it cannot be replayed to an exact position unless the
missing choice is supplied from elsewhere. A reader MUST NOT silently treat a missing response as `IT-`.

Everything derivable is omitted: how many extras are owed, whether a piece came from
stock or personal supply.

#### 3.3.1 What every choice looks like

A complete table mapping every player choice in the game to a token is in
`docs/inventory.md` section 1. Two principles: **every choice is written, even when forced** (so a
reader need not know the rules to follow the game), and **nothing derivable is written** (so there is
one way to write a game).

### 3.4 Canonical form

Two records that describe the same game MUST have the same canonical form. The canonical writer:

1. emits headers in this order: `Spec Board BoardVersion Players Modules Ruleset StartSeat Markers
   Missions Favours Position Event Site Date Seat1..Seat5 Colours Clock Result`, then (since 0.2)
   `GameId Checksum`, then unknown tags sorted alphabetically; omits absent tags; one per line;
2. normalises list-valued headers: `Markers` and `Missions` sorted, single spaces; `Favours` keeps
   display order; `Position` is re-encoded in the canonical HTN-POS spelling;
3. writes a blank line, then one line per turn: `N. S:` followed by items separated by a single
   space, no trailing space, `(`-responses separated by a space;
4. drops comments and annotations (unless asked to keep them, in which case they are written as
   `{text}` after the item and glyphs directly after the token);
5. ends the file with one LF.

Canonicalisation is idempotent.

### 3.5 Starting from a position

A record MAY start in the middle of a game, as a PGN with `SetUp`/`FEN` does. The header
`[Position "<HTN-POS>"]` says that the movetext starts from that position instead of from the standard
setup. It makes a snippet - a puzzle, a test case, an example of one rare move - self-contained.

* `Board`, `BoardVersion`, `Players` and `Modules` are still required and MUST agree with the position.
* `StartSeat`, `Markers`, `Missions` and `Favours` MUST be omitted: that state is in the position.
* The first turn line carries the position's turn number and seat; later turns continue from there:
  turn `n` belongs to seat `((SEAT - 1 + n - TURN) mod Players) + 1`, where `TURN:SEAT` is field 3. If
  the position already has actions taken (field 4), the first line holds only the rest of that turn.
* The position MUST be valid on the board, MUST be between actions (field 5 is `-`, because movetext
  has no way to continue a half-finished action), and MUST NOT be a finished game.
* Markers waiting in the queue (field 6) may be placed with `*` in the first turn.
* Hidden information stays hidden: the position gives only the count of each silver marker kind.

Two self-contained examples show what a setup alone would leave implicit:

* [A 19-action turn](test/scenarios/interleaved-bonus-actions.htn) starts with five base
  actions and four unused action markers. The last marker is used after action 15.
* [A displacement response](test/scenarios/displace-extra-first.htn) starts with just one
  empty adjacent space. The record preserves the extra merchant placement before the trader's
  relocation; the following Income closes the response. This illustrates notation, not a
  ruling on placement order.

```htn
[Spec "0.1.0-draft"]
[Board "HT-BASE-3"]
[BoardVersion "1"]
[Players "3"]
[Modules "-"]
[Position "HT-BASE-3@1 - 10:2 a0+0p0w0s0 - - GOT-QUE=3t - - - 1:5t1m:11111:0:0;2:5t1m:11111:0:0;3:5t1m:11111:0:0 1=-;2=-;3=- BRE-OSN=APg,GOS-HIL=EXg,LUN-PER=M3g A32,A42,AP3,DV2,EX2,M31 -|1=-;2=-;3=- - p"]

10. 2: Pt GOT-QUE.2 Pt GOT-QUE.3
11. 3: I3t
```

### 3.6 Game identity and checksum

Both headers are independently optional. Handwritten records and snippets may
omit either or both without changing their `Spec`. Exporters SHOULD write both,
including for partial records and records that start from a `[Position]`.
This does not change standalone HTN-POS. Records written for `0.1.0-draft`
keep the original canonical header order; if present, these two tags sort with
the extra tags in that draft. The reference `stamp` command emits 0.2 exports.

**GameId** has the form `source:id`. The source is a namespace the exporter
controls: a lowercase ASCII letter or digit followed by zero or more lowercase
ASCII letters, digits, dots, underscores, or hyphens. The ID starts with an ASCII
letter or digit; subsequent characters may also include dots, underscores,
hyphens, or tildes. IDs are case-sensitive. An exporter MUST assign one ID per
game and persist it across partial exports, corrections, and the final record.
Distinct games within a source MUST get distinct IDs, even if they contain the
same moves. A conforming reader cannot check uniqueness across files by inspecting
one file alone.

**Checksum** has the form `sha256:` followed by 64 lowercase hexadecimal digits.
To compute it:

1. Omit the entire `Checksum` header, even if one is already present.
2. Write the record in the canonical form defined for its `Spec` (3.4), without
   comments or annotation glyphs. Include `GameId` if present, all other headers (including
   unknown ones), and all turns. Keep the final LF.
3. Hash those UTF-8 bytes with SHA-256, with no byte order mark.

A validator MUST check each of these headers when present and reject a malformed
value or a digest that does not match. A formatter preserves an existing checksum; it does not silently
replace it after edits. Exporters explicitly recompute it when exporting changed
content. Changes only to line endings, insignificant formatting, comments, or
annotation glyphs leave the digest unchanged. The checksum is neither a signature
nor a revision number: it does not identify the publisher or tell which of two
different exports is newer. Before trusting a checksum for deduplication, verify
it against the record.

#### Test vector

The following partial export is already canonical. To hash it, remove only
the checksum line; retain the blank line before the first turn and the final LF.

```htn
[Spec "0.2.0-draft"]
[Board "HT-BASE-3"]
[BoardVersion "1"]
[Players "3"]
[Modules "-"]
[Markers "BRE-OSN=EXg GOS-HIL=APg LUN-PER=M3g"]
[GameId "example:abc123"]
[Checksum "sha256:45243200a309826c15a642b96104ea755dfd33102ebd0ea5dcf113dbd6476846"]

1. 1: Pt GOT-QUE.1
```

Append the next turn, shown below, without changing the ID. The new checksum
is `sha256:5bccc701d3fc7061e2898f79182b8982de8cae351406bde8c6902c69719ac1a5`.

```htn HT-BASE-3
2. 2: Pt HAM-LUB.1
```

## 4. HTN-POS: one-line positions

A position is **17 space-separated fields**. It encodes everything *public* about a position, plus the
turn sub-state needed to continue the turn. It is lossless for that information, deterministic, and
single-line. (Hidden information - the order of the silver pile - is **not** in it; only the *count
per kind* is, because that is what a player can infer.)

| # | Field | Format | Example |
|---|---|---|---|
| 1 | board | `ID@VERSION` | `HT-BASE-3@1` |
| 2 | modules | `-` or `MC`, `EF`, `MC+EF` | `-` |
| 3 | turn:seat | `N:S`; seat `0` when the game is over | `5:2` |
| 4 | turn counters | `a<actions taken>+<bonus actions>p<markers placed>w<wales used>s<scotland used>` then flags `L` London used, `W` Wales-fixed used, `S` Scotland-fixed used | `a2+0p0w0s0` |
| 5 | pending sub-step | `-` or see 4.1 | `-` |
| 6 | marker queue | `-` or `seat:KIND,...` drawn markers waiting to be placed, in draw order (`??` if unknown) | `1:EX` |
| 7 | spaces | `ROUTE=cells,...` one cell per space from `.1`; `.` empty, else `<seat><piece>`; routes with no pieces omitted | `HAM-LUB=2m1t` |
| 8 | offices | `CITY=cells[+extras],...`; cells as above in office order, `+` then the additional offices in creation order (`a1`, `a2`...), each `<seat><piece><origin>`, see 4.2 | `HAM=1t+2mx` |
| 9 | prestige | `-` or `level:seat,...` | `1:2` |
| 10 | east-west | `-` or `rank:seat,...` | `-` |
| 11 | players | `seat:<t>t<m>m:<A><P><B><K><L>:vp:postgameVp`, `;`-separated | `1:5t1m:11111:0:0;...` |
| 12 | held markers | `seat=MARKER,...` per seat, `;`-separated; `*` suffix = used | `1=EXg,A3s*;2=-` |
| 13 | board markers | `ROUTE=MARKER,...` markers lying next to routes | `BRE-OSN=EXg` |
| 14 | silver pile | `KIND<count>,...` | `EX2,M31` |
| 15 | favours | `display,...|seat=tiles;...` | `-|1=-;2=-` |
| 16 | missions | `-` or `seat=Mn;...` | `-` |
| 17 | status | `p` playing, `o` over | `p` |

### 4.1 Pending sub-steps (field 5)

A position taken *between* the messages of a multi-step action says what the game is waiting for:

| Code | Waiting for |
|---|---|
| `D<s>:ROUTE:p:u|p:n` | displaced seat `s`, origin route, displaced piece `p`, `u`nplaced/`p`laced, `n` extras owed |
| `M<remaining>.<used>[b][o][@SPACE][/p<SRC,...]` | a Move in progress: moves left and used, `b` via bonus marker, `o` own pieces allowed, `@` selected piece, `/` held pieces (Move-3) |
| `K<ROUTE>:CODE:<flags>` | use-or-decline of a permanent marker, `flags` = freed pieces `t`/`m` |
| `T<pieces>` | Place-two: pieces still to put down |
| `W<n>` | Place-two-in-Wales/Scotland: `n` pieces left |

Example: a real mid-game position (three players, turn 59, seat 3, one action taken; taken from a
self-play game on `HT-BASE-3`). Seat 1 holds an unused gold Move-3 marker, seat 3 a used gold Exchange
marker; two silver markers lie next to routes; prestige level 2 is held by seat 1 (field 9, `2:1`).

```htn-pos
HT-BASE-3@1 - 59:3 a1+0p0w0s0 - - DOR-DUI=2t2t,GOS-QUE=3t3t3t3t,GOT-QUE=3t.2t,HAL-QUE=1t,PAD-WAR=2t2t ARN=3t,DUI=3t,EMD=3m,GOS=2t,HAL=3t,HAM=1t,HIL=3t,LUB=1t,MAG=2m,MIN=2t,OSN=1t3t,PAD=3t,PER=1t 2:1 - 1:9t0m:32111:3:0;2:2t0m:31111:4:0;3:0t1m:41112:10:0 1=M3g;2=-;3=EXg* BRE-OSN=APg,HAL-QUE=A3s,HAM-LUB=DVs A31,A42,AP3,DV1,EX2,M31 -|1=-;2=-;3=- - p
```

Between the messages of a displacement (turn 10, seat 2 displaced a piece of seat 3, who must now place
it; one extra placement is owed afterwards) the pending field is `D3:GOT-QUE:t:u:1`:

```htn-pos
HT-BASE-3@1 - 10:2 a3+0p0w0s0 D3:GOT-QUE:t:u:1 - GOS-QUE=2t2t3t3t,GOT-QUE=2t2t2t,HAL-QUE=..3t3t,HAM-LUB=1t1t LUB=1t,OSN=3t - - 1:2t1m:11111:1:0;2:2t0m:21111:0:0;3:1t1m:11111:0:0 1=-;2=-;3=- BRE-OSN=APg,GOS-HIL=EXg,LUN-PER=M3g A32,A42,AP3,DV2,EX2,M31 -|1=-;2=-;3=- - p
```

And in the middle of a Move (turn 32, seat 3 has picked up the piece on `GOS-QUE.1`, two moves left):

```htn-pos
HT-BASE-3@1 - 32:3 a1+0p0w0s0 M2.0@GOS-QUE.1 - ARN-DUI=1t1t,DOR-DUI=.2t,GOS-MAG=.2t,GOS-QUE=3t3t.1t,GOT-QUE=2t.1t,LUN-PER=1t1t1t DUI=3t,GOS=2t,HAL=3t,HAM=1t,HIL=3t,LUB=1t,OSN=3t - - 1:0t1m:12111:3:0;2:2t0m:31111:1:0;3:0t0m:31111:3:0 1=-;2=-;3=EXg BRE-OSN=APg,HAL-QUE=A3s,LUN-PER=M3g A31,A42,AP3,DV2,EX2,M31 -|1=-;2=-;3=- - p
```

### 4.2 Additional offices and their order (field 8)

Additional offices are written after `+` in creation order, and each one **must** carry an origin
letter, because the origin decides which side of the city it was placed on:

| Suffix | Origin | Placed |
|---|---|---|
| `x` | Additional Post marker (`>>` reward) | to the **left** of every office then in the city |
| `g` | Green City permanent marker (`+GC`) | to the **right** of every office then in the city |

The left-to-right order of a city is rebuilt by taking the base cells in board order and replaying the
additional offices in creation order, putting each `x` office at the far left and each `g` office at the
far right. `HAM=1t+2mx` is `[2m][1t]`; Belgard (green, no base offices) `BEL=+1mg,2tx` is `[2t][1m]`,
the same line as `BEL=+2tx,1mg`. Control of a city is the seat with the most pieces in it; the seat whose
piece sits in the **rightmost** office breaks a tie. A reader can therefore decide control from the
position alone, without the game log. An additional office without an origin letter is invalid; `g` is
valid only in a green city. The record needs no change: `>>CITY:p:c` is an Additional Post office and
`+GC[CITY:p]` a Green City office, and the addresses `CITY#a1`... in a record stay in creation order.
The reference package exposes this as `Position.officeLine` and `Position.controller`.

Route ids inside a position obey the same rule as everywhere (alphabetical city codes); a decoder
rejects `LUB-HAM`. `validatePosition` additionally checks that every route, space, city and office
exists on the named board.

Structural validation is not proof that a snapshot can resume play. The
`[Position]` start currently accepts only between-action snapshots (3.5).
Pending choices such as an Income Favour response are not resumable from a
standalone HTN-POS in this version; to inspect that boundary, replay the
complete preceding record with a rules engine. A future resume extension
would need to identify the pending responder and choice, not infer them
from the active seat alone.

### Reading a few lines (from `HT-BASE-3.htn`)

```htn HT-BASE-3
1. 3: Pt GOT-QUE.1 Pt GOT-QUE.2
```
Seat 3 (the start seat) places two traders on the first two spaces of Gottingen-Quedlinburg.

```htn HT-BASE-3
2. 1: Pt GOT-QUE.3 Dt GOT-QUE.1 -t (3: Rt GOS-QUE.1 At GOS-QUE.2)
```
Seat 1 places a trader, then displaces seat 3's piece on `GOT-QUE.1` with a trader, paying one trader.
Seat 3 answers: puts the displaced trader on `GOS-QUE.1` (`R`) and one extra trader on `GOS-QUE.2` (`A`).

```htn HT-BASE-3
5. 1: M GOS-QUE.3>KAM-OSN.1 GOS-QUE.4>KAM-OSN.2 C KAM-OSN >OSN
```
Seat 1 moves two pieces onto `KAM-OSN`, completing it, and cashes the route for an office in Osnabruck.

From `HT-EAST.htn`, an Exchange marker and a displacement in one turn:

```htn HT-EAST
88. 4: M BRN-ELB.2>ALL-BRN.2 BRN-ELB.3>ALL-BRN.3 B EXg[HAL#1,HAL#2] I1t Dt BRA-TAN.2 -t (1: Rt BRA-HAL.3 At BRA-STT.1)
```

## 7. Design rationale

1. **Record vs position.** A game is a sequence of decisions; a position is a derived fact. Keeping
   both, with the record as the primary artefact, mirrors PGN/FEN and keeps records short (about 5 KB
   a game, see `docs/size-report.md`).
2. **Transcript, not rules.** HTN does not decide legality. That keeps the format independent of rules
   disputes (`docs/inventory.md` section 4 lists the engine/rulebook disagreements found) and means a
   validator is small. A full legality check is a separate tool that needs a rules engine; every
   example and corpus record in this repository passed such a check during development.
3. **Context-free tokens.** Every token means the same thing wherever it appears; no SAN-style
   disambiguation depends on the position. A reader can tokenise without knowing the board. Spaces are
   addressed absolutely (`ROUTE.n`), never "the next free one".
4. **Outcomes, not seeds.** Random events (starting markers, silver draws, mission cards, favour
   tiles, start seat) are recorded as what happened. Seeds depend on a particular implementation's
   generator and would make records unreadable by anything else.
5. **Derivable things omitted, every choice written.** Costs, supply sources, office slots and counts
   are omitted. A forced choice (the only legal space) is still written: a reader need not trust that
   it was forced, and it keeps turn structure uniform.
6. **Boards are data.** Five published boards, with versions, instead of board knowledge baked into
   readers. New boards or corrections are data changes with a version bump, not spec changes.
7. **Seats, not colours.** Records are position-independent of table seating; colours are a header.
8. **One line per turn.** Makes diffs, grep and hand-editing practical. Responses sit inside the
   displacing turn even though another seat acts, because they are part of the same action.
9. **Draw on the route.** The silver marker is drawn when a marker-bearing route is claimed, so it
   is attached to that `C` token (`=KIND`), keeping the hidden event next to its cause.
10. **Why not JSON.** Plain text moves are human-writable, one line per turn, and small; a JSON form can
    be generated from the AST.

## Appendix A. Conventions of the reference implementation

* Errors: `HtnParseException(message, line, column)`, 1-based.
* CLI (`dart run bin/htn.dart`): `parse`, `format [--keep-comments] [--write]`, `validate
  [--boards DIR]`, `stats`, `pos`, `stamp --game-id SOURCE:ID`.
