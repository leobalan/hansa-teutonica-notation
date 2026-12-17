import 'dart:io';

import 'package:htn/htn.dart';
import 'package:test/test.dart';

String read(String p) => File(p).readAsStringSync();

void main() {
  test('golden: canonical form of a messy record', () {
    final out = writeRecord(parseRecord(read('test/golden/messy.htn')));
    expect(out, read('test/golden/messy.canonical.htn'));
  });

  test('golden: canonical form with commentary kept', () {
    final out = writeRecord(parseRecord(read('test/golden/messy.htn')),
        keepCommentary: true);
    expect(out, read('test/golden/messy.commentary.htn'));
  });

  test('golden canonical files are fixed points', () {
    for (final f in ['messy.canonical.htn', 'messy.commentary.htn']) {
      final text = read('test/golden/$f');
      expect(
          writeRecord(parseRecord(text),
              keepCommentary: f.contains('commentary')),
          text,
          reason: f);
    }
  });

  final registry = BoardRegistry.load('boards');
  List<File> htnFiles(String dir) => Directory(dir).existsSync()
      ? (Directory(dir)
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.htn'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path)))
      : <File>[];
  final corpus = [
    ...htnFiles('test/corpus'),
    ...htnFiles('docs/examples'),
    ...htnFiles('test/scenarios'),
  ];

  for (final f in corpus) {
    test(
        'corpus ${f.uri.pathSegments.last}: parse, canonical fixed point, validates',
        () {
      final text = f.readAsStringSync();
      final rec = parseRecord(text);
      expect(writeRecord(rec), text,
          reason: 'corpus files are stored in canonical form');
      final errs = validateRecord(rec, registry)
          .where((d) => d.severity == Severity.error);
      expect(errs, isEmpty);
    });
  }

  test('three replacement destinations retain recorded draw order', () {
    final rec =
        parseRecord(read('test/scenarios/three-replacement-markers.htn'));
    final items = parseRecord(writeRecord(rec)).turns.single.items;
    final draws = items
        .whereType<RouteAction>()
        .map((claim) => claim.draw)
        .nonNulls
        .toList();
    final destinations = items
        .whereType<MarkerPlace>()
        .map((placement) => placement.route)
        .toList();
    expect(draws, hasLength(3));
    expect(destinations, hasLength(3));
    expect(List.generate(3, (i) => (draws[i], destinations[i])), [
      ('A3', 'HAM-LUB'),
      ('DV', 'DOR-DUI'),
      ('EX', 'ARN-DUI'),
    ]);
  });

  test('scenario preserves four interleaved action markers in a 19-action turn',
      () {
    final rec =
        parseRecord(read('test/scenarios/interleaved-bonus-actions.htn'));
    final roundTripped = parseRecord(writeRecord(rec));
    final start = roundTripped.startPosition!;
    final player = start.players.first;
    expect(registry[start.board]!.tracks['A']![player.levels.first - 1], 5);
    expect(start.held[1]!.where((m) => !m.used).map((m) => m.marker),
        unorderedEquals(['A3s', 'A3s', 'A4s', 'A4s']));
    expect(player.traders, 3);
    expect(start.pile.keys, isNot(contains('A3')));
    expect(start.pile.keys, isNot(contains('A4')));
    final markerUses = <(int, String)>[];
    var paidActions = 0;
    for (final item in roundTripped.turns.single.items) {
      if (item is Bonus) {
        markerUses.add((paidActions, item.marker));
      } else if (item is Income || item is Place || item is RouteAction) {
        paidActions++;
      } else {
        fail('Unexpected item in the bonus-actions scenario: $item');
      }
    }

    // The final +4 follows action 15, after the base actions and the first
    // three bonuses have all been spent.
    expect(markerUses, [(0, 'A4s'), (1, 'A3s'), (4, 'A3s'), (15, 'A4s')]);
    expect(paidActions, 19);
  });

  test('extra-first displacement preserves piece and destination order', () {
    // Test recorded order, not whether a rules engine permits this choice.
    final rec = parseRecord(read('test/scenarios/displace-extra-first.htn'));
    final roundTripped = parseRecord(writeRecord(rec));
    final start = roundTripped.startPosition!;
    expect(start.spaces['GOT-QUE.1'], const PosPiece(2, 't'));
    expect(start.players[1].levels.last, 2); // A second merchant is available.
    final nearby = [
      for (final route in registry[start.board]!.routes.values)
        if (route.id != 'GOT-QUE' &&
            [route.a, route.b].any({'GOT', 'QUE'}.contains))
          for (var i = 1; i <= route.spaces; i++)
            if (!start.spaces.containsKey('${route.id}.$i')) '${route.id}.$i',
    ];
    expect(nearby, ['GOS-QUE.1']);
    expect(start.spaces['GOS-HIL.1'], isNull);
    final items = roundTripped.turns.single.items;
    expect(items.last, isA<Income>()); // Not a live, unfinished response.
    final withoutRelocation =
        writeRecord(rec).replaceFirst(' Rt GOS-HIL.1', '');
    expect(
        validateRecord(parseRecord(withoutRelocation), registry)
            .any((d) => d.message.contains('exactly one R')),
        isTrue);
    final response = items.whereType<Response>().single;
    expect(response.seat, 2);
    expect(
      response.steps.map((s) => (s.kind, s.piece, s.space, s.from)).toList(),
      [('A', 'm', 'GOS-QUE.1', null), ('R', 't', 'GOS-HIL.1', null)],
    );
  });

  // Each hand-built scenario record exists to
  // exercise one token the self-play corpus never produces; pin the token.
  const tokens = {
    'move-swap': r'^1\. 1: M GOT-QUE\.1<>HAM-LUB\.1$',
    'move-then-swap': r'M HAM-STA\.1>KAM-OSN\.1 GOT-QUE\.1<>HAM-LUB\.1',
    'displace-merchant': r'Dm GOT-QUE\.1 -tt \(2: Rm .* Am ',
    'permanent-dp': r'C MAL-STR >MAL \+DP$',
    'permanent-m2-swap': r'\+M2\[ALL-BRN\.1<>ALL-BRN\.2\]',
    'permanent-pw': r'\+PW\[t@[A-Z-]+\.\d,t@[A-Z-]+\.\d\]',
    'bonus-m3-gold': r'B M3g\[-GOT-QUE\.1,-GOT-QUE\.2,\+HAM-STA\.1<GOT-QUE\.2',
    'bonus-m3-silver':
        r'B M3s\[(-[A-Z-]+\.\d,){3}(\+[A-Z-]+\.\d<[A-Z-]+\.\d,?){3}\]',
    'prestige-3': r'C COE-WAR \$3$',
    'prestige-4': r'C COE-WAR \$4$',
    'favour-tiles': r'F DA\[[\s\S]*F DC\[[\s\S]*F AS\[',
    'favour-two-tiles':
        r'^31\. 1: F DA\[A3s,EXg\]\n32\. 2:\n33\. 3:\n34\. 1: F DC\[A4s,M3g\]$',
    'displace-supply-then-board':
        r'Dm GOT-QUE\.1 -tt \(2: Rm GOS-QUE\.1 At GOS-QUE\.2 At GOS-QUE\.3<HAM-LUB\.1\)$',
    'income-favour': r'^2\. 2: I3t \(1: ITt\)$',
    'bonus-develop-all': r'B DVs\[A\] B DVs\[B\] B DVs\[K\] B DVs\[L\]',
  };
  tokens.forEach((name, pattern) {
    test('scenario $name carries its token', () {
      final text = File('test/scenarios/$name.htn').readAsStringSync();
      final body = text
          .split('\n')
          .where((l) => RegExp(r'^\d+\. ').hasMatch(l))
          .join(' ');
      expect(
          RegExp(pattern, multiLine: true)
              .hasMatch(body.replaceAll(RegExp(r' (?=\d+\. )'), '\n')),
          isTrue,
          reason: body);
    });
  });

  // These two scenarios are self-contained: a starting [Position] in the record
  // and an expected ending position beside it. The package has no rules engine,
  // so CI does not compute the end position from the moves; it checks that the
  // two positions and the movetext are consistent with each other. See
  // test/scenarios/README.md.
  (GameRecord, Position, Position) fixture(String name) {
    final rec =
        parseRecord(File('test/scenarios/$name.htn').readAsStringSync());
    final text =
        File('test/scenarios/$name.end.pos').readAsStringSync().trimRight();
    final end = Position.decode(text);
    expect(end.encode(), text);
    expect(validatePosition(end, registry), isEmpty);
    expect(validateRecord(rec, registry), isEmpty);
    return (rec, rec.startPosition!, end);
  }

  List<String> held(Position p, int seat) =>
      [for (final h in p.held[seat] ?? const []) '$h'];

  test('scenario favour-two-tiles: start, moves and end position agree', () {
    final (rec, start, end) = fixture('favour-two-tiles');
    expect(rec.turns.map((t) => t.seat), [1, 2, 3, 1]);
    final buys = [
      for (final t in rec.turns)
        for (final it in t.items)
          if (it is Favour) (t.seat, it)
    ];
    expect(buys.map((b) => (b.$1, b.$2.tile)), [(1, 'DA'), (1, 'DC')]);

    // Every marker handed in is held, unused, in the starting position...
    final paid = [for (final b in buys) ...b.$2.markers]..sort();
    expect(held(start, 1)..sort(), paid);
    // ...and is spent in the ending one.
    expect(held(end, 1)..sort(), [for (final m in paid) '$m*']);

    // Each physical marker is in exactly one place, even after spending it.
    for (final position in [start, end]) {
      final inventory = <String, int>{
        for (final e in position.pile.entries) '${e.key}s': e.value,
      };
      for (final token in [
        ...position.boardMarkers.values,
        for (final seat in position.held.keys)
          for (final marker in held(position, seat)) marker.replaceAll('*', ''),
      ]) {
        inventory.update(token, (n) => n + 1, ifAbsent: () => 1);
      }
      expect(inventory, {
        'APg': 1,
        'EXg': 1,
        'M3g': 1,
        'A3s': 2,
        'A4s': 2,
        'APs': 3,
        'DVs': 2,
        'EXs': 2,
        'M3s': 1
      });
    }

    expect(start.favourDisplay, ['DA', 'DC', 'AS']);
    expect(start.favourOwned[1], isEmpty);
    expect(end.favourDisplay, ['AS']);
    expect(end.favourOwned[1], ['DA', 'DC']);
    expect(end.favourOwned[2], isEmpty);
    expect(end.favourOwned[3], isEmpty);
    expect((end.turn, end.seat), (start.turn + rec.turns.length, 2));
  });

  test('scenario displace-supply-then-board: start, moves and end agree', () {
    final (rec, start, end) = fixture('displace-supply-then-board');
    final items = rec.turns.single.items;
    final d = items.whereType<Displace>().single;
    final r = items.whereType<Response>().single;
    expect(items, hasLength(2)); // no Move action
    expect(r.seat, 2);
    expect(r.steps.map((s) => s.kind), ['R', 'A', 'A']);
    expect(r.steps[1].from, isNull); // last supply piece: no source written
    final source = r.steps[2].from!;

    // The responder starts with one piece in supply and ends with none.
    expect((start.players[1].traders, start.players[1].merchants), (1, 0));
    expect((end.players[1].traders, end.players[1].merchants), (0, 0));

    // The source is emptied and both extra destinations are filled.
    expect(start.spaces[source], const PosPiece(2, 't'));
    expect(end.spaces.containsKey(source), isFalse);
    for (final s in r.steps) {
      expect(start.spaces.containsKey(s.space), isFalse, reason: s.space);
      expect(end.spaces[s.space], PosPiece(2, s.piece!), reason: s.space);
    }
    expect(start.spaces[d.space], const PosPiece(2, 'm'));
    expect(end.spaces[d.space], PosPiece(1, d.piece));
    // Nothing else on the routes changed.
    final touched = {d.space, source, for (final s in r.steps) s.space};
    for (final k in {...start.spaces.keys, ...end.spaces.keys}) {
      if (!touched.contains(k)) expect(end.spaces[k], start.spaces[k]);
    }

    // Only the displacement used an action; the response used none, and the
    // responder's abilities (its action budget) are unchanged.
    expect((start.actionsTaken, end.actionsTaken), (0, 1));
    expect(end.bonusActions, start.bonusActions);
    expect(end.players[1].levels, start.players[1].levels);
    expect((end.turn, end.seat), (start.turn, start.seat));
  });
}
