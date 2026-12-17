# Proposal: publish stable Mission Card IDs

HTN records assignments such as `1=M8`, but does not publish which three
cities are on `M8`. Independent engines can parse the ID but cannot score
the mission without a shared mapping. Renumbering IDs by guessing from
another game's shuffled deck risks silently changing existing results.

Publish the nine verified base-game cards as data: stable ID and three
base-board city codes. Confirm the mapping against the printed cards and the
exporter that produced the current corpus before making it normative. If a
different historical mapping was shipped, identify it rather than silently
reinterpreting old records. An independent scoring fixture should use a known
card and distinguish presence in a target city from controlling all three.

Keep hidden cards unknown in live exports. Missing assignments should not be
guessed or treated as worth zero in an exact final replay. The bundled
missions are for the base boards; any expansion-board mission set needs its
own agreed ruleset and mapping.
