# Phase 0 inventory: what a Hansa Teutonica game record has to capture

Source of truth for this inventory is the **reference engine** (an implementation of the rules used to
check this notation; not part of this repository), cross-checked against the rulebook where the engine cites it. Rulebook page references are
given only where the engine's own comments give them (p.4, p.9, p.10, p.12, p.13); the maintainer should
add the rest during review. Nothing here is copied from the rulebook; it is paraphrased.

"Seat" below means the 1-5 position in turn order, not a colour. The *active seat* is the one whose
turn it is; the *displaced seat* is whoever lost a piece to a displacement.

## 1. Choice points

Every choice a player can make is recorded, **even when it is forced** (for example the only legal
space), so that a record is a complete transcript and a reader never has to run a rules engine to know
what was chosen. Things that are *derivable* from the position and the choices already written are
omitted (see column "derived, not written").

| # | When | Who | Option space | HTN token | Derived, not written |
|---|---|---|---|---|---|
| 1 | Start of each action | active | one of: Income, Place, Displace, Move, Create route (plus bonus-marker use and, with EF, Acquire Favour); or stop early | the first character of the next token (`I P D M C B F`); stopping early is just the next turn header | number of actions allowed (from ability levels, +bonus actions) |
| 2 | Income | active | how many traders and merchants to take, up to the Bank limit and what is left in general stock | `I3t`, `I2t1m`, `I` (nothing available) | the limit |
| 2a | Income by another seat, with the Income favour tile (EF) | **holder of `IT`** | take one trader, take one merchant, or decline | `I3t (2: ITt)`, `(2: ITm)`, `(2: IT-)` right after the `I...` token | which seat is asked (the holder) |
| 3 | Place | active | piece type (trader/merchant) and any free space the rules allow | `Pt HAM-LUB.2`, `Pm ...` | legality (adjacent-city and country-permission rules) |
| 4 | Displace | active | an occupied opposing space, the replacement piece type, and which of own pieces pay the extra cost (1, or 2 when a merchant is displaced) | `Dt HAM-LUB.2 -t`, `Dm ... -tm` | the amount of the cost |
| 5 | Displacement response | **displaced seat** | where to put the displaced piece (mandatory); then 0-2 extra pieces (type, space, and a source when no stock is left); or decline the extras | `( s: Rt SPACE At SPACE[<SPACE] A- )` | how many extras are owed; source when it is stock or personal supply |
| 6 | Move | active | a sequence of 1..N single-piece moves (N from Book of Knowledge) or two-piece swaps; stopping early is allowed | `M FROM>TO FROM>TO`, `<>` for a swap | N, legality of each step |
| 7 | Create route | active | which complete own route to cash in, and the reward (see 8) | `C HAM-LUB` + reward | which pieces go back to supply |
| 8 | Route reward | active | an office in one of the two end cities (always the leftmost vacant office; no skipping), or an ability upgrade tile in an end city, or a prestige level (prestige city), or - with an Additional Post marker - an extra office | `>HAM`, `^A@GOT`, `$2`, `>>HAM:t:s` | which office slot (always the leftmost vacant one) |
| 9 | Route has a bonus marker lying on it | none (hidden draw) | the claimed marker goes to the player; a silver marker is drawn from the hidden pile | `=A3` (kind of the drawn silver marker) | the claimed marker's kind (it is on the board in the position) |
| 10 | Eastern/Britannia route with a permanent marker | active | use it or let it go | `+M2[...]` (use) / no token (decline) | - |
| 11 | Permanent marker sub-choices | active | M2: up to 2 moves, own pieces allowed; P2: where to put 2 freed pieces and which types; GC: which green city and piece; PW: 2 pieces into Wales/Scotland; DP: none | args in `[...]` | - |
| 12 | Use a held bonus marker | active | which marker and its arguments: Develop (which ability), Exchange (two offices of one city), Move-3 (picks and drops), Additional Post (chosen at route time, see 8), +3/+4 actions | `B A3s`, `B DVs[K]`, `B EXg[HAM#1,HAM#2]`, `B M3s[-S,+S<S]` | - |
| 13 | End of turn | active | where to place each marker drawn this turn | `*HAM-LUB` | - |
| 14 | Acquire Favour (EF) | active, only as first thing in a turn | which tile of the display and which two held markers to hand in; the turn then ends | `F DA[EXs,A3s]` | - |
| 15 | Setup | none (random) | start seat, the 3 starting gold markers on their routes, mission cards, favour display | headers `StartSeat`, `Markers`, `Missions`, `Favours` | - |
| 16 | Promo selection | table | which silver markers to include | `SilverPool` counts (SPEC 3.3.2) | never draw order |
| 17 | Exchange Bonus Marker | active | opponent and used marker | `B XBs[2,A3s]` | new ownership and used states |
| 18 | Deploy Tribute or Block | active | route | `B TRs[HAM-LUB]`, `B BLs[HAM-LUB]` | owner commits one trader |
| 19 | Tribute after an office | owner, possibly active | pieces transferred | `(1: TRtm)` | endpoint trigger |
| 20 | Ordinary Place on a blocked route | active | piece(s) returned | `Pt HAM-LUB.1 [BP=m]` | Block owner also pays |

Choices the UI has but that are **not** moves, and so have no token: selecting a piece then changing
your mind; a Move cancelled before any piece moved; the game offering "end turn" (ending is implicit in
the next turn header); undo (the engine has it, a record is the post-undo history).

## 2. Randomness and hidden information

| Event | Visible to | How HTN records it |
|---|---|---|
| Which gold marker lies on each starting route | all | `Markers` header, outcome (not a seed) |
| Who starts | all | `StartSeat` header |
| Silver pile order | hidden | each draw as `=KIND` on the route that claimed the marker. Subtract draws from `SilverPool` or the standard twelve; for a position start, use field 14 |
| Mission cards dealt (MC) | owner only during play | `Missions` header (complete once the game is over) |
| Favour tiles revealed (EF) | all | `Favours` header |
| The AI's tie-breaks | - | not part of the game |

No dice. Seeds are never recorded; replay uses the recorded outcomes (the replayer forces each draw to
the recorded kind).

## 3. Per-board facts

All five boards are published as versioned data (`boards/*.json`, schema in `boards/schema.json`).

| Board | Players | Cities | Routes | Offices | Spaces | Merchant-only spaces | Permanent markers | Green cities | Cities to end | Prestige city | East-West |
|---|---|---:|---:|---:|---:|---:|---|---|---:|---|---|
| HT-BASE-3 | 3 | 27 | 32 | 57 | 101 | 0 | - | - | 10 | COE | ARN, STE |
| HT-BASE-45 | 4, 5 | 27 | 34 | 62 | 107 | 0 | - | - | 10 | COE | ARN, STE |
| HT-EAST | 3, 4, 5 | 28 | 32 | 55 | 98 | 6 | DAN-MAL P2, MAL-STR DP, MAL-VIS GC, STR-WIS M2 | BEL, DRE, WRN | 10 | KON | LUB, DAN |
| HT-BRIT-3 | 3 | 26 | 35 | 60 | 111 | 7 | CAL-CTB M2, CAL-SOU PW, CAR-IOM M2 | - | 8 | PLY | OXF, YOR |
| HT-BRIT-45 | 4, 5 | 30 | 40 | 72 | 121 | 9 | CAL-CTB M2, CAL-SOU PW | - | 8 | PLY | OXF, YOR |

Britannia also has country permissions: routes in Wales/Scotland need a permission earned at Cardiff,
Carlisle or London (rulebook p.12). These are tracked in the HTN-POS
position (`w`, `s`, `L`, `W`, `S` flags) but need no token: a permission is a consequence of a recorded
route.

Ability tracks (all boards): Actions 2,3,3,4,4,5 per turn; Privilege 1-4; Bank 3,5,7,unlimited
(income limit); City keys 1,2,2,3,4; Book of knowledge 2,3,4,5 (moves). Upgrade tiles sit in one city
per ability (HT-EAST has two in Waren).

## 4. Rules questions (engine versus rulebook)

Collected while reading the engine. None blocks the notation: HTN records what was chosen and does not
decide legality. They matter for the *validator* and for anyone who treats the engine as the rules.
Rulebook page numbers to be filled in by the maintainer.

1. **No 2-player game.** Neither the engine nor the board data supports 2 players; HTN `Players` is
   3-5 only. Confirm there is no official 2-player variant to cover.
2. **Displacement ring fallback.** When the displaced player has no free space in the nearest ring of
   routes, the engine widens the search ring by ring (and, with the Free Passage favour, anywhere).
   Confirm the rulebook's "nearest" wording agrees. HTN records the chosen space either way.
3. **Engine picks the board piece for an extra displacement placement** when the player does not name one
   (legacy path, also used by the AI). The rulebook gives the displaced player the choice. HTN always
   writes the lifted piece (`At S<S`), so a recorded game is faithful to what the engine did; but the
   engine's *default* choice may differ from a human's.
4. **Place-two-into-Wales/Scotland (`PW`): engine picks the source piece** (no source in the message).
   Same treatment as 3.
5. **Mission Cards exist only on the base boards** in the engine (they name base-board cities). The
   rulebook p.10 may allow them with expansions; unresolved. HTN allows `MC` on any board but the
   validator warns off the base boards.
6. **A bare route action** (`C ROUTE` with no reward) - **resolved.** The rulebook lets a player
   complete the route without taking the office, ability upgrade or special prestige reward; route
   scoring and any marker are handled as usual. HTN allows bare `C ROUTE`.
7. **Additional-office numbering on green cities** - **resolved by a format change.** An Additional Post
   office goes to the *left* of the others, while Establish-Green-City-Post (`GC`) adds to the *right*,
   and the rightmost office breaks control ties. HTN-POS field 8 still numbers additional offices
   `a1..an` in creation order, but each now carries an origin letter (`x` Additional Post, `g` Green
   City), from which left-to-right order and control are rebuilt (SPEC 4.2).
8. **Early stop of a Move** (ending it with fewer than N moves) is allowed once at least one piece moved;
   the rulebook text on "up to N" should be checked.
