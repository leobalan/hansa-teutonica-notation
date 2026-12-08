import 'package:htn/htn.dart';
import 'package:test/test.dart';

const legacy = '''
[Spec "0.1.0-draft"]
[Board "HT-BASE-3"]
[BoardVersion "1"]
[Players "3"]
[Modules "-"]
[Markers "BRE-OSN=EXg GOS-HIL=APg LUN-PER=M3g"]

1. 1: Pt GOT-QUE.1
''';
const id = 'playhansa:abc123';
const first =
    'sha256:2cc92c4320fcce52577381f20872fe4dfcafb206a243a0c2d4cb9ccb130a684a';
const next =
    'sha256:cf253ecb4332dc572b2f02e76f2dd24daaa1afd64747cfca2e701d64049f00cb';

void main() {
  final registry = BoardRegistry.load('boards');
  List<String> errors(GameRecord record) => validateRecord(record, registry)
      .where((d) => d.severity == Severity.error)
      .map((d) => d.message)
      .toList();
  final seed = parseRecord(legacy);
  final stamped = stampRecord(seed, gameId: id);
  final exported = writeRecord(stamped);

  test('legacy 0.1 still validates without identity or checksum', () {
    expect(errors(seed), isEmpty);
    expect(writeRecord(seed), legacy);
    final old = parseRecord(
        legacy.replaceFirst('\n\n', '\n[GameId "old"]\n[Checksum "old"]\n\n'));
    expect(errors(old), isEmpty);
    expect(writeRecord(old), contains('[Checksum "old"]\n[GameId "old"]\n\n'));
  });

  test('0.2 requires both headers and checks their syntax', () {
    final bare = parseRecord(legacy.replaceFirst('0.1.0-draft', '0.2.0-draft'));
    expect(
        errors(bare), ['missing [GameId] header', 'missing [Checksum] header']);
    expect(errors(parseRecord(exported.replaceFirst(id, 'bad id'))),
        contains(contains('source:id')));
    expect(errors(parseRecord(exported.replaceFirst(first, 'sha256:short'))),
        contains(contains('64 lowercase hex digits')));
    expect(
        () => stampRecord(seed, gameId: 'noNamespace'), throwsFormatException);
  });

  test('partial and extended exports match the published vectors', () {
    expect(stamped.header('Checksum'), first);
    expect(errors(parseRecord(exported)), isEmpty);
    final later = parseRecord('${exported}2. 2: Pt HAM-LUB.1\n');
    expect(errors(later), contains(contains('does not match')));
    final restamped = stampRecord(later, gameId: id);
    expect(restamped.header('GameId'), stamped.header('GameId'));
    expect(restamped.header('Checksum'), next);
    expect(errors(restamped), isEmpty);
    expect(writeRecord(stampRecord(restamped, gameId: id)),
        writeRecord(restamped));
    expect(() => stampRecord(later, gameId: 'playhansa:other'),
        throwsFormatException);
    expect(seed.header('GameId'), isNull);
  });

  test('canonicalization ignores whitespace, comments, glyphs and CRLF', () {
    final noisy = exported
        .replaceFirst('Pt GOT-QUE.1', 'Pt    GOT-QUE.1!? {drop this}')
        .replaceFirst('BRE-OSN=EXg GOS-HIL=APg LUN-PER=M3g',
            ' LUN-PER=M3g   GOS-HIL=APg BRE-OSN=EXg ')
        .replaceAll('\n', '\r\n');
    final read = parseRecord(noisy);
    expect(recordChecksum(read), first);
    expect(errors(read), isEmpty);
    expect(writeRecord(read), exported);
    expect(writeRecord(read, keepCommentary: true), contains('{drop this}'));
  });

  test('content changes invalidate the digest without silently repairing it',
      () {
    for (final edit in [
      exported.replaceFirst('GOT-QUE.1', 'GOT-QUE.2'),
      exported.replaceFirst(id, 'playhansa:other'),
      exported.replaceFirst('\n\n', '\n[ExportNote "caf\u00e9"]\n\n'),
    ]) {
      final read = parseRecord(edit);
      expect(errors(read), contains(contains('does not match')));
      expect(writeRecord(read), contains('[Checksum "$first"]'));
    }
    expect(stampRecord(seed, gameId: 'playhansa:other').header('Checksum'),
        isNot(first));
  });
}
