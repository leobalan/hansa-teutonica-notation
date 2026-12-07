import 'dart:convert';
import 'dart:io';

import 'package:htn/htn.dart';
import 'package:test/test.dart';

/// A test-only second version of HT-BASE-3, derived at run time from the
/// published file (so no copy of the board data is committed): route GOT-QUE
/// has 4 spaces instead of 3 and Hamburg has a fourth office.
String writeSecondVersion() {
  final d = jsonDecode(File('boards/HT-BASE-3.json').readAsStringSync())
      as Map<String, dynamic>;
  d['version'] = 2;
  (d['routes'] as List).firstWhere((r) => r['id'] == 'GOT-QUE')['spaces'] = 4;
  ((d['cities'] as List).firstWhere((c) => c['code'] == 'HAM')['offices']
          as List)
      .add({'piece': 't', 'privilege': 4});
  final dir = Directory.systemTemp.createTempSync('htn-boards-');
  File('${dir.path}/HT-BASE-3.json').writeAsStringSync(jsonEncode(d));
  return dir.path;
}

final secondVersion = writeSecondVersion();
final registry = BoardRegistry.load('boards', extraDirs: [secondVersion]);

String header(String version, {String modules = '"-"'}) => '''
[Spec "0.1.0-draft"]
[Board "HT-BASE-3"]
${version.isEmpty ? '' : '[BoardVersion "$version"]'}
[Players "3"]
${modules.isEmpty ? '' : '[Modules $modules]'}
[StartSeat "2"]
[Markers "BRE-OSN=APg GOS-HIL=EXg LUN-PER=M3g"]
''';

List<String> errors(String h, String body) => [
      for (final d in validateRecord(parseRecord('$h\n$body\n'), registry))
        if (d.severity == Severity.error) d.message
    ];

const pos = 'HT-BASE-3@V - 10:2 a0+0p0w0s0 - - GOT-QUE=...2t HAM=...3t '
    '- - 1:2t1m:11111:0:0;2:2t0m:21111:0:0;3:1t1m:11111:0:0 1=-;2=-;3=- '
    '- A32,A42,AP3,DV2,EX2,M31 -|1=-;2=-;3=- - p';

void main() {
  tearDownAll(() => Directory(secondVersion).deleteSync(recursive: true));

  test('both versions are installed; [] gives the newest', () {
    expect(registry.versionsOf('HT-BASE-3'), [1, 2]);
    expect(registry['HT-BASE-3']!.version, 2);
    expect(registry.resolve('HT-BASE-3', 1)!.routes['GOT-QUE']!.spaces, 3);
    expect(registry.resolve('HT-BASE-3', 2)!.routes['GOT-QUE']!.spaces, 4);
    expect(registry.resolve('HT-BASE-3', 3), isNull);
    expect(registry.versionsOf('HT-NOPE'), isEmpty);
  });

  test('an old record keeps its original route and office addresses', () {
    const turn = '1. 2: Pt GOT-QUE.4';
    expect(errors(header('1'), turn), contains(contains('only 3')));
    expect(errors(header('2'), turn), isEmpty);
    // The same exact pair is used for the rest of the record.
    expect(errors(header('1'), '1. 2: Pt GOT-QUE.3'), isEmpty);
  });

  test('an old position keeps its original office addresses', () {
    final v1 = Position.decode(pos.replaceFirst('@V', '@1'));
    final v2 = Position.decode(pos.replaceFirst('@V', '@2'));
    List<String> perrors(Position p) => [
          for (final d in validatePosition(p, registry))
            if (d.severity == Severity.error) d.message
        ];
    expect(perrors(v1), contains(contains('GOT-QUE.4')));
    expect(perrors(v1), contains(contains('HAM#4')));
    expect(perrors(v2), isEmpty);
    expect(Position.decode(pos.replaceFirst('@V', '@3')).boardVersion, 3);
    expect(perrors(Position.decode(pos.replaceFirst('@V', '@3'))),
        contains(contains('unknown board version 3')));
  });

  test('a missing BoardVersion is an error', () {
    expect(
        errors(header(''), ''), contains(contains('missing [BoardVersion]')));
  });

  test('an unknown BoardVersion is an error', () {
    expect(errors(header('9'), ''), contains(contains('unknown BoardVersion')));
    expect(errors(header('x'), ''), contains(contains('unknown BoardVersion')));
  });

  test('a missing Modules is an error; explicit "-" is valid', () {
    expect(errors(header('1', modules: ''), ''),
        contains(contains('missing [Modules]')));
    expect(errors(header('1'), ''), isEmpty);
  });

  test('duplicate id and version in the registry is rejected', () {
    expect(() => BoardRegistry.load('boards', extraDirs: ['boards']),
        throwsFormatException);
  });
}
