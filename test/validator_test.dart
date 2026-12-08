import 'package:htn/htn.dart';
import 'package:test/test.dart';

final registry = BoardRegistry.load('boards');

const hdr = '''
[Spec "0.1.0-draft"]
[Board "HT-BASE-3"]
[BoardVersion "1"]
[Players "3"]
[Modules "-"]
[StartSeat "2"]
[Markers "BRE-OSN=APg GOS-HIL=EXg LUN-PER=M3g"]
''';

List<String> errors(String body, {String header = hdr}) => [
      for (final d in validateRecord(parseRecord('$header\n$body\n'), registry))
        if (d.severity == Severity.error) d.message
    ];

void main() {
  test('a correct record is valid', () {
    expect(errors('1. 2: Pt GOT-QUE.1 Pt GOT-QUE.2\n2. 3: I3t\n3. 1: I3t'),
        isEmpty);
  });

  test('unknown board', () {
    expect(errors('', header: hdr.replaceFirst('HT-BASE-3', 'HT-NOPE')),
        isNotEmpty);
  });

  test('player count not supported by the board', () {
    expect(errors('', header: hdr.replaceFirst('"3"', '"5"')),
        contains(contains('does not support 5 players')));
  });

  test('turns must be numbered consecutively', () {
    expect(
        errors('1. 2: I3t\n3. 1: I3t'), contains(contains('out of sequence')));
  });

  test('seats rotate from StartSeat', () {
    expect(
        errors('1. 2: I3t\n2. 1: I3t'), contains(contains('expected seat 3')));
  });

  test('unknown route', () {
    expect(errors('1. 2: Pt YYY-ZZZ.1'), contains(contains('unknown route')));
  });

  test('space number beyond route length', () {
    expect(errors('1. 2: Pt GOT-QUE.9'), contains(contains('only')));
  });

  test('trader on a merchant-only space (East)', () {
    final h = hdr.replaceFirst('HT-BASE-3', 'HT-EAST').replaceFirst(
        RegExp(r'\[Markers.*\]'),
        '[Markers "BRA-TAN=EXg KUL-STT=APg ALL-BRN=M3g"]');
    expect(errors('1. 2: Pt DAN-MAL.4', header: h),
        contains(contains('merchant')));
    expect(errors('1. 2: Pm DAN-MAL.4', header: h), isEmpty);
  });

  test('Markers must hold one each of EXg, APg and M3g, in any order', () {
    const routes = ['BRE-OSN', 'GOS-HIL', 'LUN-PER'];
    const kinds = ['EXg', 'APg', 'M3g'];
    final perms = [
      for (final a in kinds)
        for (final b in kinds)
          for (final c in kinds)
            if ({a, b, c}.length == 3) [a, b, c]
    ];
    expect(perms, hasLength(6));
    String h(List<String> k) => hdr.replaceFirst(
        RegExp(r'\[Markers.*\]'),
        '[Markers "${[
          for (var i = 0; i < 3; i++) '${routes[i]}=${k[i]}'
        ].join(' ')}"]');
    for (final p in perms) {
      expect(errors('', header: h(p)), isEmpty, reason: p.join(' '));
    }
    for (final bad in [
      ['EXg', 'EXg', 'M3g'],
      ['APg', 'APg', 'APg'],
      ['EXg', 'APg', 'DVg'],
      ['EXg', 'APg', 'A3g'],
    ]) {
      expect(errors('', header: h(bad)), contains(contains('exactly one')),
          reason: bad.join(' '));
    }
  });

  test('reward city must be an end of the route', () {
    expect(errors('1. 2: C GOT-QUE >HAM'), contains(contains('not an end')));
  });

  test('permanent marker only where the board has one', () {
    expect(errors('1. 2: C GOT-QUE +M2[GOT-QUE.1>GOT-QUE.2]'),
        contains(contains('has no permanent marker')));
  });

  test('response must follow a displacement', () {
    expect(errors('1. 2: I3t (3: Rt GOT-QUE.1)'),
        contains(contains('must follow')));
  });

  test('a seat cannot respond to itself', () {
    expect(errors('1. 2: Dt GOT-QUE.1 -t (2: Rt GOT-QUE.1)'),
        contains(contains('cannot respond to its own')));
  });

  test('more marker placements than draws', () {
    expect(errors('1. 2: *GOS-HIL'), contains(contains('marker placement')));
  });

  test('Britannia checks country restrictions from the route, not the city',
      () {
    final h = hdr
        .replaceFirst('HT-BASE-3', 'HT-BRIT-45')
        .replaceFirst('[Players "3"]', '[Players "4"]')
        .replaceFirst(RegExp(r'\[Markers.*\]'),
            '[Markers "COV-NOT=APg LAN-RIC=EXg SAL-SOU=M3g"]');
    List<String> check(String items) => errors('1. 2: $items', header: h);
    for (final route in ['CDF-MON', 'CAR-FAL']) {
      expect(check('C SAL-SOU =A3 *$route'),
          contains(contains('Welsh or Scottish')));
    }
    expect(check('C SAL-SOU =A3 *DUR-YOR'), isEmpty);
    expect(check('M LAN-RIC.1>CDF-MON.1'),
        contains(contains('country transition')));
    expect(check('M CDF-MON.1>LAN-RIC.1'), isEmpty);
    expect(check('M CDF-MON.1<>LAN-RIC.1'),
        contains(contains('country transition')));
    expect(check('B M3g[-CDF-MON.1,+CAR-FAL.1<CDF-MON.1]'),
        contains(contains('country transition')));
    expect(check('C CAL-CTB +M2[CDF-MON.1>CAR-FAL.1]'),
        contains(contains('country transition')));
    expect(
        check('C CAL-SOU +PW[t@DUR-YOR.1]'), contains(contains('must place')));
    expect(check('C CAL-SOU +PW[t@CDF-MON.1,t@CAR-FAL.1]'), isEmpty);
  });

  test('favour tile needs module EF', () {
    expect(
        errors('1. 2: F DA[EXs,A3s]'), contains(contains('require module EF')));
  });

  test('Markers header must use the board\'s starting routes', () {
    expect(errors('', header: hdr.replaceFirst('BRE-OSN', 'GOT-QUE')),
        contains(contains('not a starting-marker route')));
  });
}
