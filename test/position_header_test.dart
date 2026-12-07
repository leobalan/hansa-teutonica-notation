import 'package:htn/htn.dart';
import 'package:test/test.dart';

final registry = BoardRegistry.load('boards');

String pos({
  String board = 'HT-BASE-3@1',
  String modules = '-',
  String turn = '10:2',
  String pending = '-',
  String queue = '-',
  String spaces = 'GOT-QUE=3t',
  String status = 'p',
}) =>
    '$board $modules $turn a0+0p0w0s0 $pending $queue $spaces - - - '
    '1:5t1m:11111:0:0;2:5t1m:11111:0:0;3:5t1m:11111:0:0 1=-;2=-;3=- '
    'BRE-OSN=APg,GOS-HIL=EXg,LUN-PER=M3g A32,A42,AP3,DV2,EX2,M31 '
    '-|1=-;2=-;3=- - $status';

String record(String position,
        {String turns = '10. 2: Pt GOT-QUE.2\n11. 3: I3t',
        String extra = '',
        String modules = '-'}) =>
    '[Spec "0.1.0-draft"]\n[Board "HT-BASE-3"]\n[BoardVersion "1"]\n'
    '[Players "3"]\n[Modules "$modules"]\n$extra[Position "$position"]\n'
    '\n$turns\n';

List<String> errors(String text) => [
      for (final d in validateRecord(parseRecord(text), registry))
        if (d.severity == Severity.error) d.message
    ];

void main() {
  test('parses, exposes the start position and validates', () {
    final rec = parseRecord(record(pos()));
    expect(rec.startPosition!.turn, 10);
    expect(rec.startPosition!.spaces['GOT-QUE.1'], const PosPiece(3, 't'));
    expect(validateRecord(rec, registry), isEmpty);
    expect(writeRecord(rec), record(pos()));
  });

  test('without the header there is no start position', () {
    final rec = parseRecord('[Spec "0.1.0-draft"]\n\n1. 1: I3t\n');
    expect(rec.startPosition, isNull);
  });

  test('canonical order puts Position after the setup headers', () {
    final p = pos();
    final messy = '[Event "x"]\n[Position "$p"]\n[Modules "-"]\n'
        '[Players "3"]\n[BoardVersion "1"]\n[Board "HT-BASE-3"]\n'
        '[Spec "0.1.0-draft"]\n\n10. 2: I3t\n';
    final tags = [
      for (final l in writeRecord(parseRecord(messy)).split('\n'))
        if (l.startsWith('[')) l.substring(1, l.indexOf(' '))
    ];
    expect(tags, [
      'Spec', 'Board', 'BoardVersion', 'Players', 'Modules', 'Position', //
      'Event'
    ]);
  });

  test('turn numbers and seats continue from the position', () {
    expect(errors(record(pos(), turns: '1. 2: I3t')),
        contains(contains('expected 10')));
    expect(errors(record(pos(), turns: '10. 1: I3t')),
        contains(contains('expected seat 2')));
    expect(errors(record(pos(), turns: '10. 2: I3t\n11. 1: I3t')),
        contains(contains('expected seat 3')));
    expect(errors(record(pos(), turns: '10. 2: I3t\n11. 3: I3t\n12. 1: I3t')),
        isEmpty);
  });

  test('the position itself is validated', () {
    expect(errors(record('nonsense')), contains(contains('[Position]')));
    expect(errors(record(pos(spaces: 'GOT-QUE=...3t'))),
        contains(contains('only 3 spaces')));
  });

  test('headers must agree with the position', () {
    expect(errors(record(pos(board: 'HT-BASE-45@1'))),
        contains(contains('but [Board] is')));
    expect(errors(record(pos(board: 'HT-BASE-3@2'))),
        contains(contains('but [BoardVersion] is')));
    expect(errors(record(pos(modules: 'EF'))),
        contains(contains('modules do not match')));
    expect(errors(record(pos(modules: 'EF'), modules: 'EF')), isEmpty);
  });

  test('setup headers are omitted with Position', () {
    for (final h in [
      '[StartSeat "2"]\n',
      '[Markers "BRE-OSN=APg GOS-HIL=EXg LUN-PER=M3g"]\n',
      '[Favours "DA DC AS"]\n',
      '[Missions "1=M1"]\n',
    ]) {
      expect(errors(record(pos(), extra: h)),
          contains(contains('must be omitted')),
          reason: h);
    }
  });

  test('no start in the middle of an action or after the game', () {
    expect(errors(record(pos(pending: 'W1'))),
        contains(contains('between actions')));
    expect(errors(record(pos(turn: '10:0', status: 'o'))),
        contains(contains('finished game')));
  });

  test('queued markers may be placed in the first turn', () {
    const turns = '10. 2: *HAM-LUB';
    expect(errors(record(pos(queue: '2:EX'), turns: turns)), isEmpty);
    expect(
        errors(record(pos(), turns: turns)), contains(contains('only 0 draw')));
  });
}
