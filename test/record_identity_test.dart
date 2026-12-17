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
const id = 'example:abc123';
const first =
    'sha256:45243200a309826c15a642b96104ea755dfd33102ebd0ea5dcf113dbd6476846';
const next =
    'sha256:5bccc701d3fc7061e2898f79182b8982de8cae351406bde8c6902c69719ac1a5';

void main() {
  final registry = BoardRegistry.load('boards');
  List<String> errors(GameRecord record) => validateRecord(record, registry)
      .where((d) => d.severity == Severity.error)
      .map((d) => d.message)
      .toList();
  final seed = parseRecord(legacy);
  final stamped = stampRecord(seed, gameId: id);
  final exported = writeRecord(stamped);

  test('both supported drafts read and validate without a version warning', () {
    for (final record in [seed, parseRecord(exported)]) {
      expect(record.specVersionWarning, isNull);
      expect(validateRecord(record, registry), isEmpty);
    }
  });

  test('canonical payment order does not mutate the record or the display', () {
    final input = legacy
        .replaceFirst('[Modules "-"]', '[Modules "EF"]\n[Favours "IT DA XA"]')
        .replaceFirst('Pt GOT-QUE.1', 'F IT[M3g,APg]');
    final reversed = parseRecord(input);
    final canonical = parseRecord(input.replaceFirst('M3g,APg', 'APg,M3g'));
    final a = stampRecord(reversed, gameId: id);
    final b = stampRecord(canonical, gameId: id);
    expect(a.header('Checksum'), b.header('Checksum'));
    expect(writeRecord(a), writeRecord(b));
    expect(writeRecord(a), contains('F IT[APg,M3g]'));
    expect(writeRecord(a), contains('[Favours "IT DA XA"]'));
    expect(
        (reversed.turns.single.items.single as Favour).markers, ['M3g', 'APg']);
  });

  for (final version in ['0.1.0-draft', '0.2.0-draft']) {
    test('$version accepts neither, either, or both optional headers', () {
      final text = legacy.replaceFirst('0.1.0-draft', version);
      for (final withId in [false, true]) {
        for (final withChecksum in [false, true]) {
          final unsigned = parseRecord(withId
              ? text.replaceFirst('\n\n', '\n[GameId "$id"]\n\n')
              : text);
          final record = withChecksum
              ? GameRecord([
                  ...unsigned.headers,
                  Header('Checksum', recordChecksum(unsigned)),
                ], unsigned.turns)
              : unsigned;
          final formatted = writeRecord(record);
          final reparsed = parseRecord(formatted);
          expect(validateRecord(reparsed, registry), isEmpty);
          expect(reparsed.header('Spec'), version);
          expect(reparsed.header('GameId'), withId ? id : isNull);
          expect(reparsed.header('Checksum'),
              withChecksum ? recordChecksum(unsigned) : isNull);
          if (!withId && !withChecksum) expect(formatted, text);
          if (withId && withChecksum && version == '0.1.0-draft') {
            expect(formatted, contains(']\n[GameId "$id"]\n\n'));
          }
        }
      }
    });

    test('$version rejects each malformed or mismatched header on its own', () {
      final text = legacy.replaceFirst('0.1.0-draft', version);
      List<String> withHeader(String header) =>
          errors(parseRecord(text.replaceFirst('\n\n', '\n$header\n\n')));
      expect(withHeader('[GameId "bad id"]'), contains(contains('source:id')));
      expect(withHeader('[Checksum "sha256:short"]'),
          contains(contains('64 lowercase hex digits')));
      expect(withHeader('[Checksum "$first"]'),
          contains(contains('does not match')));
    });
  }

  test('stamp rejects malformed GameId', () {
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
    expect(() => stampRecord(later, gameId: 'example:other'),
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
      exported.replaceFirst(id, 'example:other'),
      exported.replaceFirst('\n\n', '\n[ExportNote "caf\u00e9"]\n\n'),
    ]) {
      final read = parseRecord(edit);
      expect(errors(read), contains(contains('does not match')));
      expect(writeRecord(read), contains('[Checksum "$first"]'));
    }
    expect(stampRecord(seed, gameId: 'example:other').header('Checksum'),
        isNot(first));
  });
}
