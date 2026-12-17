import 'package:htn/htn.dart';
import 'package:test/test.dart';

const sample =
    'HT-BASE-3@1 - 59:3 a1+0p0w0s0 - - DOR-DUI=2t2t,GOS-QUE=3t3t3t3t,GOT-QUE=3t.2t,HAL-QUE=1t,PAD-WAR=2t2t '
    'ARN=3t,DUI=3t,EMD=3m,GOS=2t,HAL=3t,HAM=1t,HIL=3t,LUB=1t,MAG=2m,MIN=2t,OSN=1t3t,PAD=3t,PER=1t 2:1 - '
    '1:9t0m:32111:3:0;2:2t0m:31111:4:0;3:0t1m:41112:10:0 1=M3g;2=-;3=EXg* '
    'BRE-OSN=APg,HAL-QUE=A3s,HAM-LUB=DVs A31,A42,AP3,DV1,EX2,M31 -|1=-;2=-;3=- - p';

void main() {
  test('sample position round-trips byte for byte', () {
    final p = Position.decode(sample);
    expect(p.encode(), sample);
  });

  test('decoded fields', () {
    final p = Position.decode(sample);
    expect(p.board, 'HT-BASE-3');
    expect(p.seat, 3);
    expect(p.turn, 59);
    expect(p.spaces['DOR-DUI.2'], const PosPiece(2, 't'));
    expect(p.offices['EMD#1'], const PosPiece(3, 'm'));
    expect(p.players.length, 3);
    expect(p.held[3]!.single.used, isTrue);
    expect(p.prestige, {2: 1});
    expect(p.over, isFalse);
  });

  test('wrong field count', () {
    expect(
        () => Position.decode('HT-BASE-3@1 -'), throwsA(isA<PosException>()));
  });

  test('bad turn field names its field', () {
    final bad = sample.replaceFirst(' 59:3 ', ' x:3 ');
    try {
      Position.decode(bad);
      fail('expected error');
    } on PosException catch (e) {
      expect(e.field, 3);
    }
  });

  test('bad pending marker rejected', () {
    final bad = sample.replaceFirst(' - - ', ' Z9 1:EX ');
    expect(() => Position.decode(bad), throwsA(isA<PosException>()));
  });

  final registry = BoardRegistry.load('boards');

  test('saved positions reject invalid seats, abilities and queued markers',
      () {
    List<String> check(String text) =>
        validatePosition(Position.decode(text), registry)
            .map((d) => d.message)
            .toList();
    expect(check(sample.replaceFirst(';2:2t0m:31111', ';1:2t0m:99999')),
        containsAll([contains('each seat'), contains('ability level')]));
    expect(
        check(sample.replaceFirst(' - - DOR-DUI=', ' - 5:ZZ DOR-DUI=')),
        containsAll(
            [contains('seat 5 out of range'), contains('queued marker ZZ')]));
    expect(check(sample.replaceFirst(' - - DOR-DUI=', ' - 3:?? DOR-DUI=')),
        isEmpty);
    expect(check(sample.replaceFirst('59:3', '59:0')),
        contains(contains('exactly when')));
    expect(() => Position.decode(sample.replaceFirst(' - - ', ' Dnonsense - ')),
        throwsA(isA<PosException>()));
    expect(check(sample.replaceFirst(' - - ', ' D5:GOT-QUE:t:u:1 - ')),
        contains(contains('pending displacement')));
  });

  test('saved mission assignments cannot duplicate seats or cards', () {
    final mc = sample.replaceFirst(' - 59:', ' MC 59:');
    String withDeal(String deal) => mc.replaceFirst(' - p', ' $deal p');
    expect(() => Position.decode(withDeal('1=M1;1=M2')),
        throwsA(isA<PosException>()));
    expect(
        validatePosition(Position.decode(withDeal('1=M1;2=M1')), registry)
            .map((d) => d.message),
        contains(contains('dealt twice')));
    expect(
        validatePosition(Position.decode(withDeal('1=M1;2=M2;3=M3')), registry),
        isEmpty);
  });

  test('the sample is a valid position on its board', () {
    expect(validatePosition(Position.decode(sample), registry), isEmpty);
  });

  test('decode rejects a non-alphabetical route id', () {
    final bad = sample.replaceFirst('DOR-DUI=', 'DUI-DOR=');
    expect(() => Position.decode(bad), throwsA(isA<PosException>()));
    final bad2 = sample.replaceFirst('HAM-LUB=DVs', 'LUB-HAM=DVs');
    expect(() => Position.decode(bad2), throwsA(isA<PosException>()));
  });

  test('validatePosition rejects ids that are not on the board', () {
    List<String> errs(String t) => [
          for (final d in validatePosition(Position.decode(t), registry))
            d.message
        ];
    expect(errs(sample.replaceFirst('DOR-DUI=', 'AAA-BBB=')),
        contains(contains('unknown route')));
    expect(errs(sample.replaceFirst('DOR-DUI=2t2t', 'DOR-DUI=2t2t2t2t2t')),
        contains(contains('only')));
    expect(errs(sample.replaceFirst('ARN=3t', 'ZZZ=3t')),
        contains(contains('unknown city')));
    expect(errs(sample.replaceFirst('EMD=3m', 'EMD=3m3m3m3m3m3m')),
        contains(contains('offices')));
    expect(errs(sample.replaceFirst('HT-BASE-3@1', 'HT-NOPE@1')),
        contains(contains('unknown board')));
  }, skip: false);

  test('game over uses seat 0', () {
    final over = sample
        .replaceFirst(' 59:3 ', ' 70:0 ')
        .replaceAll(RegExp(r' p$'), ' o');
    final p = Position.decode(over);
    expect(p.over, isTrue);
    expect(p.encode(), over);
  });

  group('green-city office order (standalone, no game log)', () {
    final registry = BoardRegistry.load('boards');
    String east(String offices) => 'HT-EAST@1 - 12:1 a0+0p0w0s0 - - - $offices '
        '- - 1:4t2m:11111:0:0;2:4t2m:11111:0:0;3:4t2m:11111:0:0 1=-;2=-;3=- '
        '- A32,A42,AP3,DV2,EX2,M31 -|1=-;2=-;3=- - p';

    // Belgard is a green city with no base offices. Seat 1 made a post with the
    // Green City marker first (it goes right); seat 2 then used an Additional
    // Post marker (it goes left).
    final both = east('BEL=+1mg,2tx');

    test('round-trips byte for byte and keeps both origins', () {
      final p = Position.decode(both);
      expect(p.encode(), both);
      expect(p.offices['BEL#a1'], const PosPiece(1, 'm', viaGreen: true));
      expect(p.offices['BEL#a2'], const PosPiece(2, 't', viaMarker: true));
      expect(validatePosition(p, registry), isEmpty);
    });

    test('left-to-right order is rebuilt from the position alone', () {
      final p = Position.decode(both);
      expect(
          p.officeLine('BEL').map((e) => e.$1).toList(), ['BEL#a2', 'BEL#a1']);
      expect(p.officeLine('BEL').map((e) => e.$2!.seat).toList(), [2, 1]);
    });

    test('the rightmost office breaks the control tie', () {
      expect(Position.decode(both).controller('BEL'), 1);
      // Same two pieces, the other creation order: the Additional Post office
      // is still on the left, so the Green City owner still controls.
      final other = Position.decode(east('BEL=+2tx,1mg'));
      expect(other.officeLine('BEL').map((e) => e.$2!.seat).toList(), [2, 1]);
      expect(other.controller('BEL'), 1);
      // A second Additional Post piece for seat 2 breaks the tie by count.
      final three = Position.decode(east('BEL=+1mg,2tx,2tx'));
      expect(three.officeLine('BEL').map((e) => e.$1).toList(),
          ['BEL#a3', 'BEL#a2', 'BEL#a1']);
      expect(three.controller('BEL'), 2);
    });

    test('base offices stay between the two kinds of additional office', () {
      final p = Position.decode(east('LUB=1t+2tx,3tx'));
      expect(p.officeLine('LUB').map((e) => e.$1).toList(),
          ['LUB#a2', 'LUB#a1', 'LUB#1']);
      expect(p.controller('LUB'), isNotNull);
    });

    test('an additional office must name its origin', () {
      expect(() => Position.decode(east('BEL=+1m')), throwsA(anything));
      expect(
          () => Position(
                board: 'HT-EAST',
                boardVersion: 1,
                modules: const [],
                turn: 1,
                seat: 1,
                offices: const {'BEL#a1': PosPiece(1, 't')},
                players: Position.decode(both).players,
              ).encode(),
          throwsStateError);
    });

    test('a Green City office needs a green city', () {
      final bad = Position.decode(east('ALL=+1mg'));
      expect(
          validatePosition(bad, registry),
          contains(isA<Diagnostic>()
              .having((d) => d.message, 'message', contains('green city'))));
    });
  });
}
