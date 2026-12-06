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
}
