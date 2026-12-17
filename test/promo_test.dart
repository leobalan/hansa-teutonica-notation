import 'dart:io';

import 'package:htn/htn.dart';
import 'package:test/test.dart';

final registry = BoardRegistry.load('boards');
String scenario(String name) => File('test/scenarios/promo-$name.htn')
    .readAsStringSync()
    .replaceAll('\r\n', '\n');
final mixed = scenario('mixed');
final resumed = scenario('resume');
final position = parseRecord(resumed).startPosition!;
final setup = mixed.split('[SilverPool').first;
final resumeHeader = resumed.split('\n\n').first;

List<String> errors(String text) => [
      for (final d in validateRecord(parseRecord(text), registry))
        if (d.severity == Severity.error) d.message
    ];

String withPool(String pool) => '$setup[SilverPool "$pool"]\n\n';
String resume(String items) => '$resumeHeader\n\n13. 1: $items\n';

void main() {
  test('Block annotation is distinct from displacement and survives format',
      () {
    final text = resume('Pt HAM-LUB.1   [BP=m]!? Dt HAM-LUB.2 -t');
    final items = parseRecord(text).turns.single.items;
    expect((items.first as Place).pay, 'm');
    expect((items.last as Displace).pay, 't');
    expect(writeRecord(parseRecord(text)),
        resume('Pt HAM-LUB.1 [BP=m] Dt HAM-LUB.2 -t'));

    for (final spelling in [
      'Pt HAM-LUB.1 -m',
      'Pt HAM-LUB.1 [BP=]',
      'Pt HAM-LUB.1 [BP=x]',
      'Pt HAM-LUB.1 [BP=ttt]',
      'Pt HAM-LUB.1 [bp=m]',
      'Dt HAM-LUB.1 [BP=m]',
      'Dt HAM-LUB.1 -m [BP=t]',
    ]) {
      expect(() => parseRecord(resume(spelling)),
          throwsA(isA<HtnParseException>()),
          reason: spelling);
    }
  });

  test('the turn-13 snapshot and the original transcript agree on supplies',
      () {
    // Only this fixture: base desks, no upgrades, all route pieces are
    // traders, and each bare claim returns every piece to general stock.
    final record = parseRecord(mixed);
    final pool = parseSilverCounts(record.header('SilverPool')!);
    final supply = [5, 6, 7];
    final stock = [6, 5, 4];
    final merchants = [1, 1, 1];
    final deployed = <RouteEffect>[];
    final board = registry.resolve(position.board, position.boardVersion)!;
    for (final turn in record.turns.take(12)) {
      final i = turn.seat - 1;
      for (final item in turn.items) {
        if (item is Income) {
          supply[i] += item.traders;
          stock[i] -= item.traders;
        } else if (item is Place) {
          supply[i]--;
        } else if (item is RouteAction) {
          stock[i] += board.routes[item.route]!.spaces;
          final kind = item.draw!;
          if (pool.update(kind, (n) => n - 1) == 0) pool.remove(kind);
        } else if (item is Bonus) {
          supply[i]--;
          deployed.add((
            route: item.args.single,
            kind: item.marker.substring(0, 2),
            owner: turn.seat
          ));
        }
      }
    }
    expect(position.effects, unorderedEquals(deployed));
    expect(position.pile, pool);
    expect(position.players.map((p) => p.traders), supply);
    expect(position.players.map((p) => p.merchants), merchants);
    expect(stock, [8, 7, 6]);
    final continuation = parseRecord(resumed);
    expect(record.turns.skip(12).expand((t) => t.items).map(writeItem),
        continuation.turns.expand((t) => t.items).map(writeItem));

    // Seat 1 places three traders, pays m,t,t and claims an office.
    // One trader stays in the office and two return to general stock.
    for (final turn in continuation.turns.where((t) => t.seat == 1)) {
      for (final item in turn.items) {
        if (item is Income) {
          supply[0] += item.traders;
          stock[0] -= item.traders;
        } else if (item is Place) {
          supply[0]--;
          if (item.pay == 'm') {
            merchants[0]--;
          } else {
            expect(item.pay, 't');
            supply[0]--;
            stock[0]++;
          }
        } else if (item is RouteAction) {
          expect(item.reward!.kind, RewardKind.office);
          stock[0] += 2;
        } else if (item is Response) {
          expect(item.seat, 1);
          expect(item.steps.single.piece, 'tm');
          supply[0]++;
          stock[0]--;
          merchants[0]++;
        }
      }
    }
    expect([supply[0], merchants[0], stock[0]], [1, 1, 8]);
  });

  test('all six promos can be drawn in one game, two of each kind', () {
    final full = mixed
        .split('13. 1:')
        .first
        .replaceFirst('A31,A41,AP2,BL1,DV2,EX2,M31,TR1,XB1',
            'A31,A41,AP1,BL2,DV1,EX1,M31,TR2,XB2')
        .replaceFirst('=A3 ', '=TR ')
        .replaceFirst('=EX ', '=BL ')
        .replaceFirst('=DV ', '=XB ');
    expect(errors(full), isEmpty);
    expect(writeRecord(parseRecord(full)), full);
    expect(errors('${full}13. 1: C HAM-LUB =TR'),
        contains(contains('no TR left')));
  });

  test('duplicate effects survive; a Favour payment is used, not deployed', () {
    final twice = resume('Pt HAM-LUB.1 [BP=tm]')
        .replaceFirst('HAM-LUB=TR1', 'HAM-LUB=BL2');
    expect(errors(twice), isEmpty);
    expect(writeRecord(parseRecord(twice)), twice);
    final favour = resume('F IT[EXg,TRs]')
        .replaceFirst('[Modules "-"]', '[Modules "EF"]')
        .replaceFirst('@1 - 13:1', '@1 EF 13:1')
        .replaceFirst('1=EXg;', '1=EXg,TRs;')
        .replaceFirst(',HAM-LUB=TR1', '')
        .replaceFirst('-|1=-', 'IT,DC,AS|1=-');
    expect(errors(favour), isEmpty);
    expect(errors('${favour}14. 2: C HAM-STA >HAM (1: TRtt)'),
        contains(contains('no Tribute')));
  });

  test('all 1,393 physical silver selections: standard to all six promos', () {
    const limits = {
      'A3': 2,
      'A4': 2,
      'AP': 3,
      'DV': 2,
      'EX': 2,
      'M3': 1,
      'XB': 2,
      'BL': 2,
      'TR': 2
    };
    final counts = List.filled(7, 0);
    final pool = <String, int>{};
    void visit(int index, int left, int promos) {
      if (index == limits.length) {
        if (left != 0) return;
        final canonical = writeSilverCounts(pool);
        final input = withPool(canonical.split(',').reversed.join(','));
        expect(errors(input), isEmpty, reason: input);
        expect(writeRecord(parseRecord(input)), withPool(canonical));
        final snapshot = Position.decode(position.encode())
          ..effects = []
          ..held = {}
          ..boardMarkers = {
            'BRE-OSN': 'EXg',
            'GOS-HIL': 'M3g',
            'LUN-PER': 'APg'
          }
          ..pile = parseSilverCounts(canonical);
        final decoded = Position.decode(snapshot.encode());
        expect(decoded.pile, snapshot.pile);
        expect(validatePosition(decoded, registry), isEmpty);
        counts[promos]++;
        return;
      }
      final kind = limits.keys.elementAt(index);
      for (int n = 0; n <= limits[kind]! && n <= left; n++) {
        pool[kind] = n;
        visit(index + 1, left - n, promos + (index >= 6 ? n : 0));
      }
    }

    visit(0, 12, 0);
    expect(counts, [1, 18, 120, 322, 480, 330, 122]);
    expect(writeRecord(parseRecord('$setup\n')), '$setup\n');
    expect(writeSilverCounts(standardSilverPool), 'A32,A42,AP3,DV2,EX2,M31');
  });

  test('gold cannot be replaced; silver quantities are bounded and unambiguous',
      () {
    for (final bad in [
      'TR1',
      'A32,A42,AP3,DV2,EX2,M31,XB1',
      'A31,A31,AP2,BL1,DV2,EX2,M31,TR1,XB1',
      'BL3,AP3,DV2,EX2,M31,XB1',
      'AP4,BL2,DV2,EX2,TR1,XB1',
      'A30,A42,AP3,DV2,EX2,M31',
      'ZZ2',
      'XBg'
    ]) {
      expect(errors(withPool(bad)), contains(contains('SilverPool')),
          reason: bad);
    }
    for (final k in promoKinds) {
      expect(errors(mixed.replaceFirst('EXg', '${k}g')), isNotEmpty);
      expect(errors(mixed.replaceFirst('EXg', '${k}s')), isNotEmpty);
      expect(isMarker('${k}g'), isFalse);
      expect(errors('${setup}\n1. 1: C BRE-OSN =$k'),
          contains(contains('SilverPool')));
    }
    expect(errors(mixed.replaceFirst('=BL ', '=TR ')),
        contains(contains('no TR left')));
    expect(errors(mixed.replaceFirst('TR1,XB1', 'XB2')),
        contains(contains('no TR left')));
    expect(errors(mixed.replaceFirst('=TR ', '')),
        contains(contains('missing silver draw')));
    expect(
        errors(
            resumed.replaceFirst('[Position', '[SilverPool "XB1"]\n[Position')),
        contains(contains('omitted with [Position]')));
  });

  test(
      'collectible, Tribute and Block coexist; only the collectible changes on a claim',
      () {
    expect(position.encode().split(' '), hasLength(17));
    expect(position.boardMarkers['HAM-LUB'], 'A3s');
    expect(position.effects, [
      (route: 'HAM-LUB', kind: 'BL', owner: 2),
      (route: 'HAM-LUB', kind: 'TR', owner: 1),
    ]);
    for (final record in [mixed, resumed]) {
      expect(errors(record), isEmpty);
      expect(writeRecord(parseRecord(record)), record);
      expect(
          errors(
              '${record}20. 2: Pt HAM-LUB.1 [BP=t] C HAM-STA >HAM (1: TRtt)'),
          isEmpty);
      expect(errors('${record}20. 2: Pt HAM-LUB.1'),
          contains(contains('Block payment')));
    }
    expect(errors(resume('Pt HAM-LUB.1 [BP=t]')), isEmpty);
    expect(errors(resume('Pt HAM-STA.1 [BP=t]')),
        contains(contains('Block payment')));
    expect(errors(resume('M HAM-STA.1>HAM-LUB.1 Dt HAM-LUB.2 -t')), isEmpty);
    expect(errors(resume('Pt HAM-LUB.1 [BP=tm]')),
        contains(contains('Block payment')));
  });

  test('exchange consumes the right used marker, never a deployed effect', () {
    for (final change in ['[3,M3g]', '[2,TRs]', '[5,M3g]', '[2,EXg]']) {
      expect(errors(resumed.replaceFirst('[2,M3g]', change)),
          contains(contains('used marker')));
    }
    expect(
        errors(
            resumed.replaceFirst('B XBs[2,M3g]', 'B XBs[2,M3g] B XBs[2,M3g]')),
        contains(contains('does not hold')));
    expect(errors(mixed.replaceFirst('TRs[HAM-LUB]', 'TRs[AAA-ZZZ]')),
        contains(contains('unknown promo route')));
    expect(errors(mixed.replaceFirst('TRs[HAM-LUB]', 'BLs[HAM-LUB]')),
        contains(contains('does not hold')));
  });

  test(
      'Tribute follows offices, including self and multiple recipients, not bare claims',
      () {
    for (final mix in ['tm', 'tt', 'mm', 't', 'm', '-']) {
      final input = resume('C HAM-STA >HAM (1: TR$mix)');
      expect(errors(input), isEmpty);
      expect(writeRecord(parseRecord(input)), input);
    }
    expect(errors(resume('C HAM-STA (1: TRtt)')),
        contains(contains('no Tribute')));
    expect(errors(resume('C HAM-STA >HAM (2: TRtt)')),
        contains(contains('no Tribute')));
    expect(errors(resume('C HAM-STA >HAM I')),
        contains(contains('missing Tribute')));
    expect(errors(resume('C HAM-STA >HAM\n14. 2: I')),
        contains(contains('missing Tribute')));
    expect(errors(resume('C HAM-STA >HAM')), isEmpty); // live prefix
    final both = resume('C HAM-STA >HAM (1: TRtm) (2: TRtt) I')
        .replaceFirst('HAM-LUB=BL2', 'HAM-LUB=TR2');
    expect(errors(both), isEmpty);
    expect(errors(both.replaceFirst('(2: TRtt) ', '')),
        contains(contains('missing Tribute')));
    final extra = resume('C HAM-STA >>HAM:t:g (1: TRtt)')
        .replaceFirst('1=EXg;2=M3g;3=APg,XBs', '1=EXg,APg;2=M3g;3=XBs');
    expect(errors(extra), isEmpty);
  });

  test(
      'snapshot inventory includes held, used, queued, on-route and deployed markers',
      () {
    final queued = resume('*HAM-STA')
        .replaceFirst(' - - - - - - 1:', ' - 1:XB - - - - 1:')
        .replaceFirst('3=APg,XBs', '3=APg');
    expect(errors(queued), isEmpty);
    expect(writeRecord(parseRecord(queued)), queued);
    final spent = resume('I').replaceFirst('XBs ', 'XBs* ');
    expect(errors(spent), isEmpty);
    expect(writeRecord(parseRecord(spent)), spent);
    for (final bad in [
      resumed.replaceFirst('BL2', 'BL5'),
      resumed.replaceFirst('HAM-LUB=BL2', 'AAA-ZZZ=BL2'),
      resumed.replaceFirst('3=APg,XBs', '3=APg,XBs,TRs*'),
      resumed.replaceFirst('3=APg,XBs', '3=APg'),
      resumed.replaceFirst('APg,XBs', 'EXg,XBs'),
      resumed.replaceFirst('AP2,DV1', 'TR2,DV1'),
      resumed.replaceFirst('A41,AP2', 'A41,A41,AP2'),
      resumed.replaceFirst('HAM-LUB=A3s', 'HAM-LUB=A3s,HAM-LUB=XBs'),
    ]) {
      expect(errors(bad), isNotEmpty, reason: bad);
    }
  });

  test('the standard gold trio stays independent of the pool on every board',
      () {
    for (final board in registry.allBoards) {
      for (final players in board.playerCounts) {
        for (final first in ['EXg', 'M3g', 'APg']) {
          final others = ['EXg', 'M3g', 'APg']..remove(first);
          for (final second in others) {
            final kinds = [
              first,
              second,
              others.firstWhere((k) => k != second)
            ];
            final routes = board.startMarkerRoutes.toList()..sort();
            final markers = [
              for (var i = 0; i < 3; i++) '${routes[i]}=${kinds[i]}'
            ].join(' ');
            final input = withPool('A31,A41,AP1,BL2,DV1,EX1,M31,TR2,XB2')
                .replaceFirst('HT-BASE-3', board.id)
                .replaceFirst('[Players "3"]', '[Players "$players"]')
                .replaceFirst(
                    '[BoardVersion "1"]', '[BoardVersion "${board.version}"]')
                .replaceFirst('BRE-OSN=EXg GOS-HIL=M3g LUN-PER=APg', markers);
            expect(errors(input), isEmpty, reason: input);
            expect(writeRecord(parseRecord(input)), input);
          }
        }
      }
    }
  });

  test('East green-city office triggers Tribute even on another route', () {
    final east = resume('C MAL-VIS +GC[BEL:t] (1: TRtt) I')
        .replaceAll('HT-BASE-3', 'HT-EAST')
        .replaceAll('HAM-LUB', 'ANK-BEL')
        .replaceAll('DOR-DUI', 'BEL-DAN')
        .replaceAll('GOS-MAG', 'BEL-KUL');
    expect(errors(east), isEmpty);
    expect(errors(east.replaceFirst(' (1: TRtt)', '')),
        contains(contains('missing Tribute')));
  });

  test('unambiguous promo spelling and isolated responses', () {
    for (final item in [
      'B XBg[2,A3s]',
      'B XBs[2]',
      'B XBs[1,ZZs]',
      'B BLs',
      'B TRs[HAM-LUB.1]',
      '(1: TRttt)',
      '(1: TRt ITt)'
    ]) {
      expect(() => parseRecord(resume(item)), throwsA(isA<HtnParseException>()),
          reason: item);
    }
  });
}
