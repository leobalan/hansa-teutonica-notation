import 'package:htn/htn.dart';
import 'package:test/test.dart';

final registry = BoardRegistry.load('boards');

String record(String turns, {String modules = 'EF'}) => '''
[Spec "0.1.0-draft"]
[Board "HT-BASE-3"]
[BoardVersion "1"]
[Players "3"]
[Modules "$modules"]
[StartSeat "1"]
[Markers "BRE-OSN=EXg GOS-HIL=M3g LUN-PER=APg"]
${modules.contains('EF') ? '[Favours "IT DC AS"]' : ''}

$turns
''';

const buy = '1. 1: F IT[A3s,EXg]';

List<Diagnostic> diags(String turns, {String modules = 'EF'}) =>
    validateRecord(parseRecord(record(turns, modules: modules)), registry);
List<String> errors(String t, {String modules = 'EF'}) => [
      for (final d in diags(t, modules: modules))
        if (d.severity == Severity.error) d.message
    ];
List<String> warnings(String t) => [
      for (final d in diags(t))
        if (d.severity == Severity.warning) d.message
    ];

void main() {
  test('Favour purchases use the display and consume the entire turn', () {
    List<Diagnostic> check(String turns, {String display = 'IT DC AS'}) =>
        validateRecord(
            parseRecord(record(turns).replaceFirst('IT DC AS', display)),
            registry);
    expect(check(buy), isEmpty);
    expect(check('', display: 'IT IT AS').single.message, contains('twice'));
    expect(check('1. 1: F DA[A3s,EXg]').single.message,
        contains('not in the display'));
    expect(check('1. 1: I3t F IT[A3s,EXg]').single.message,
        contains('start of the turn'));
    final legacy = check('$buy I3t').single;
    expect(legacy.severity, Severity.warning);
    expect(legacy.message, contains('no gameplay'));
    expect(check('$buy F DC[A3s,EXg]').map((d) => d.message),
        contains(contains('only one Favour')));
  });

  group('Income favour response', () {
    for (final (name, tok, piece) in [
      ('trader', 'ITt', 't'),
      ('merchant', 'ITm', 'm'),
      ('decline', 'IT-', null),
    ]) {
      test('$name parses, round-trips and validates', () {
        final text = record('$buy\n2. 2: I3t (1: $tok)');
        final rec = parseRecord(text);
        final items = rec.turns[1].items;
        expect(items[0], isA<Income>());
        final r = items[1] as Response;
        expect(r.seat, 1);
        expect(r.isIncomeFavour, isTrue);
        expect(r.steps.single.kind, 'I');
        expect(r.steps.single.piece, piece);
        expect(writeRecord(rec), text);
        expect(errors('$buy\n2. 2: I3t (1: $tok)'), isEmpty);
        expect(warnings('$buy\n2. 2: I3t (1: $tok)'), isEmpty);
      });
    }

    test('a group for a seat that does not hold IT is rejected', () {
      expect(errors('$buy\n2. 2: I3t (1: ITt)'), isEmpty);
      expect(errors('$buy\n2. 2: I3t (1: ITt) (3: ITm)'),
          contains(contains('does not hold')));
    });

    test('a tile is unique: a second purchase is rejected, holder unchanged',
        () {
      const both = '$buy\n2. 2: F IT[A3s,EXg]\n3. 3: I3t (2: ITm)';
      expect(errors(both), contains(contains('IT is already held by seat 1')));
      expect(errors(both), contains(contains('seat 2 does not hold')));
      // The first buyer still answers; the same seat cannot buy it again.
      expect(errors('$buy\n2. 2: F IT[A3s,EXg]\n3. 3: I3t (1: ITm)'),
          [contains('already held')]);
      expect(errors('$buy\n2. 2: I\n3. 3: I\n4. 1: F IT[A3s,EXg]'),
          [contains('already held')]);
      // Not only IT: every tile.
      expect(errors('1. 1: F DC[A3s,EXg]\n2. 2: F DC[A3s,EXg]'),
          [contains('DC is already held')]);
    });

    test('only with module EF', () {
      expect(errors('1. 1: I3t (2: ITt)', modules: '-'),
          contains(contains('requires module EF')));
    });

    test('the seat must hold IT', () {
      expect(errors('1. 1: I3t (2: ITt)'),
          contains(contains('does not hold the Income favour tile')));
      expect(errors('$buy\n2. 2: I3t (3: ITt)'),
          contains(contains('does not hold')));
    });

    test('must directly follow an income, and never by the active seat', () {
      expect(errors('$buy\n2. 2: Pt GOT-QUE.1 (1: ITt)'),
          contains(contains('must follow an income')));
      expect(errors('$buy\n2. 2: I\n3. 3: I\n4. 1: I3t (1: ITt)'),
          contains(contains('cannot respond to its own')));
    });

    test('a group holds exactly one IT step', () {
      expect(() => parseRecord(record('$buy\n2. 2: I3t (1: ITt ITm)')),
          throwsA(isA<HtnParseException>()));
      expect(() => parseRecord(record('$buy\n2. 2: I3t (1: ITx)')),
          throwsA(isA<HtnParseException>()));
    });

    test('a missing response is flagged as a warning, not an error', () {
      const t = '$buy\n2. 2: I3t';
      expect(errors(t), isEmpty);
      expect(warnings(t), contains(contains('no response')));
      // An income that took nothing offers nothing to the holder.
      expect(warnings('$buy\n2. 2: I'), isEmpty);
      // The holder's own income does not.
      expect(warnings('$buy\n2. 2: Pt GOT-QUE.1\n3. 3: Pt GOT-QUE.2'), isEmpty);
    });

    test('not a displacement response', () {
      expect(errors('$buy\n2. 2: Dt GOT-QUE.1 -t (1: ITt)'),
          contains(contains('must follow an income')));
      expect(errors('$buy\n2. 2: Dt GOT-QUE.1 -t (1: Rt GOT-QUE.2) (1: ITt)'),
          contains(contains('must follow an income')));
    });
  });
}
