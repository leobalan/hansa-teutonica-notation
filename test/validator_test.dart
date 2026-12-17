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

  test('validate warns for a different 0.x Spec', () {
    final rec = parseRecord(hdr.replaceFirst('0.1.0-draft', '0.1.1'));
    final warning = validateRecord(rec, registry).single;
    expect(warning.severity, Severity.warning);
    expect(warning.message, contains('0.1.1'));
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

  test('completed displacement needs one R, which may follow an extra', () {
    const prefix = '1. 2: Dt GOT-QUE.1 -t ';
    const next = '\n2. 3: I3t';
    expect(errors('$prefix(1: Am GOS-QUE.1 Rt GOS-HIL.1)$next'), isEmpty);
    expect(errors('$prefix(1: A-)$next'), contains(contains('exactly one R')));
    expect(errors('$prefix(1: Rt GOS-QUE.1 Rt GOS-QUE.2)'),
        contains(contains('only relocate one')));
    expect(errors('$prefix(1: Am GOS-QUE.1)'), isEmpty);
    expect(errors('$prefix(1: Rt GOS-QUE.1 A- At GOS-QUE.2)'),
        contains(contains('after A-')));
    expect(errors('$prefix(1: Am GOS-QUE.1) (3: Rt GOS-HIL.1)'),
        contains(contains('one seat')));
  });

  test('more marker placements than draws', () {
    expect(errors('1. 2: *GOS-HIL'), contains(contains('marker placement')));
  });

  test('East: a replacement cannot be placed on a permanent-marker route', () {
    final h = hdr.replaceFirst('HT-BASE-3', 'HT-EAST').replaceFirst(
        RegExp(r'\[Markers.*\]'),
        '[Markers "ALL-BRN=M3g BRA-TAN=EXg KUL-STT=APg"]');
    expect(errors('1. 2: C BRA-TAN =A3 *MAL-STR', header: h),
        ['marker placement: MAL-STR already has a permanent bonus marker']);
    expect(errors('1. 2: C BRA-TAN =A3 *HAL-MAG', header: h), isEmpty);
  });

  test('Britannia: a replacement cannot be placed on a permanent-marker route',
      () {
    final h = hdr.replaceFirst('HT-BASE-3', 'HT-BRIT-3').replaceFirst(
        RegExp(r'\[Markers.*\]'),
        '[Markers "COV-NOT=APg LAN-RIC=EXg SAL-SOU=M3g"]');
    expect(errors('1. 2: C SAL-SOU =A3 *CAL-CTB', header: h),
        ['marker placement: CAL-CTB already has a permanent bonus marker']);
    expect(errors('1. 2: C SAL-SOU =A3 *DUR-YOR', header: h), isEmpty);
  });

  test('Missions validates assignments without guessing hidden cards', () {
    final mc = hdr.replaceFirst('[Modules "-"]', '[Modules "MC"]');
    List<Diagnostic> check(String deal) => validateRecord(
        parseRecord('$mc[Missions "$deal"]\n\n1. 2: I3t\n'), registry);
    expect(check('1=M1 2=M2 3=M3'), isEmpty);
    expect(check('1=M1').single.severity, Severity.warning);
    final bad = check('1=M1 1=M2 2=M1 3=M99 4=M3').map((d) => d.message);
    expect(
        bad,
        containsAll([
          contains('listed twice'),
          contains('dealt twice'),
          contains('invalid assignment'),
          contains('out of range')
        ]));
  });

  test('replacement placements close a continuing turn', () {
    const claim = '1. 2: C GOS-HIL =A3';
    expect(errors(claim), isEmpty); // May be a live prefix or terminal.
    expect(errors('$claim\n2. 3: I3t'), contains(contains('unplaced')));
    expect(errors('$claim *HAM-LUB\n2. 3: I3t'), isEmpty);
    expect(errors('$claim *HAM-LUB I3t'),
        contains(contains('only marker placements')));
    expect(errors('$claim C BRE-OSN =EX *HAM-LUB *HAM-LUB'),
        contains(contains('two replacement markers')));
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
    // Ordinary Move: each country can reach itself and England only.
    const england = 'LAN-RIC';
    const countries = [england, 'CDF-MON', 'CAR-FAL'];
    for (final from in countries) {
      for (final to in countries) {
        final illegal = contains(contains('country transition'));
        expect(check('M $from.1>$to.2'),
            from == to || to == england ? isEmpty : illegal,
            reason: 'Move $from to $to');
        for (final action in [
          'B M3g[-$from.1,+$to.2<$from.1]',
          'C CAL-CTB +M2[$from.1>$to.2]',
        ]) {
          expect(check(action), from == to ? isEmpty : illegal, reason: action);
        }
      }
    }
    expect(check('M CDF-MON.1<>LAN-RIC.1'),
        contains(contains('country transition')));
    expect(
        check('C CAL-SOU +PW[t@DUR-YOR.1]'), contains(contains('must place')));
    expect(check('C CAL-SOU +PW[t@CDF-MON.1,t@CAR-FAL.1]'), isEmpty);
  });

  test('Additional Post is a route reward, not a standalone bonus', () {
    expect(errors('1. 2: B APg'), contains(contains('>> route reward')));
  });

  test('Move Three can hold pieces only at the live end of a record', () {
    const lift = '1. 2: B M3s[-HAM-LUB.1]';
    expect(errors(lift), isEmpty);
    expect(errors('$lift I'), contains(contains('place all held')));
    expect(errors('$lift\n2. 3: I'), contains(contains('place all held')));
    expect(errors('1. 2: B M3s[-HAM-LUB.1,+HAM-STA.1<HAM-LUB.1] I'), isEmpty);
    expect(errors('1. 2: B M3s[+HAM-STA.1<HAM-LUB.1]'),
        contains(contains('currently held')));
    expect(errors('1. 2: B M3s[-HAM-LUB.1,-HAM-LUB.1]'),
        contains(contains('already held')));
    expect(errors('1. 2: B M3s[-HAM-LUB.1,-HAM-LUB.2,-HAM-STA.1,-HAM-STA.2]'),
        contains(contains('at most three')));
  });

  test('Exchange checks base office adjacency and Additional Trading Posts',
      () {
    expect(errors('1. 2: B EXg[HAM#1,HAM#2]'), isEmpty);
    expect(errors('1. 2: B EXg[HAM#1,HAM#3]'), contains(contains('adjacent')));
    expect(errors('1. 2: B EXg[HAM#a1,HAM#1]'),
        contains(contains('Additional Trading Post')));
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
