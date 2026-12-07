import 'dart:io';

import 'package:htn/htn.dart';
import 'package:test/test.dart';

/// Every HTN and HTN-POS example in the prose documents must be valid on a
/// real board. Fenced blocks are annotated: ```htn (a full record),
/// ```htn BOARD (turn lines only, checked against BOARD), ```htn-pos.
/// A block holding a turn line or a position without an annotation fails.
final registry = BoardRegistry.load('boards');

class Block {
  final String file;
  final int line;
  final String info;
  final String body;
  Block(this.file, this.line, this.info, this.body);
  @override
  String toString() => '$file:$line';
}

List<Block> blocks(String path) {
  final lines = File(path).readAsLinesSync();
  final out = <Block>[];
  for (var i = 0; i < lines.length; i++) {
    if (!lines[i].startsWith('```')) continue;
    final info = lines[i].substring(3).trim();
    final start = i + 1;
    var j = start;
    while (j < lines.length && !lines[j].startsWith('```')) {
      j++;
    }
    out.add(Block(path, start, info, lines.sublist(start, j).join('\n')));
    i = j;
  }
  return out;
}

final docs = [
  'SPEC.md',
  'README.md',
  'REVIEW.md',
  'CHANGELOG.md',
  ...Directory('docs')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.md'))
      .map((f) => f.path),
];

final turnLine = RegExp(r'^\d+\. [1-5]: \S', multiLine: true);
final posLine = RegExp(r'^HT-[A-Z0-9-]+@\d+ ', multiLine: true);

List<String> errorsOf(List<Diagnostic> ds) => [
      for (final d in ds)
        if (d.severity == Severity.error) d.toString()
    ];

/// Wraps turn-only lines in a header for [boardId] so they can be validated.
GameRecord wrap(String boardId, String turns) {
  final board = registry[boardId]!;
  final first = RegExp(r'^\d+\. ([1-5]):', multiLine: true).firstMatch(turns)!;
  final startSeat = int.parse(first.group(1)!);
  final maxSeat = RegExp(r'[1-5](?=:)')
      .allMatches(turns)
      .map((m) => int.parse(m.group(0)!))
      .fold(0, (a, b) => a > b ? a : b);
  final players = board.playerCounts.firstWhere((p) => p >= maxSeat);
  var n = 0;
  final renumbered = turns
      .split('\n')
      .map((l) => RegExp(r'^\d+\. ').hasMatch(l)
          ? l.replaceFirst(RegExp(r'^\d+'), '${++n}')
          : l)
      .join('\n');
  const kinds = ['EXg', 'APg', 'M3g'];
  final markers = ([...board.startMarkerRoutes]..sort())
      .indexed
      .map((e) => '${e.$2}=${kinds[e.$1]}')
      .join(' ');
  return parseRecord(
      '[Spec "0.1.0-draft"]\n[Board "$boardId"]\n[BoardVersion "${board.version}"]\n'
      '[Players "$players"]\n[Modules "MC+EF"]\n[StartSeat "$startSeat"]\n[Markers "$markers"]\n\n$renumbered\n');
}

void main() {
  for (final path in docs) {
    for (final b in blocks(path)) {
      final parts = b.info.split(RegExp(r'\s+'));
      if (parts.first == 'htn' && parts.length == 1) {
        test('$b: full record validates', () {
          final r = parseRecord(b.body);
          expect(errorsOf(validateRecord(r, registry)), isEmpty);
          expect(writeRecord(r).trim(), b.body.trim(),
              reason: 'examples are shown in canonical form');
        });
      } else if (parts.first == 'htn') {
        test('$b: turns validate on ${parts[1]}', () {
          expect(registry[parts[1]], isNotNull);
          final r = wrap(parts[1], b.body);
          expect(errorsOf(validateRecord(r, registry)), isEmpty);
        });
      } else if (parts.first == 'htn-pos') {
        test('$b: position decodes, validates and round-trips', () {
          final p = Position.decode(b.body.trim());
          expect(p.encode(), b.body.trim());
          expect(errorsOf(validatePosition(p, registry)), isEmpty);
        });
      } else {
        test('$b: unannotated block holds no HTN', () {
          expect(turnLine.hasMatch(b.body), isFalse,
              reason: 'annotate this block as ```htn BOARD');
          expect(posLine.hasMatch(b.body), isFalse,
              reason: 'annotate this block as ```htn-pos');
        });
      }
    }
  }

  // Inline tokens: any route-shaped or office-shaped token in the prose must
  // follow the canonical rules and exist on some published board.
  const placeholders = {'AAA-BBB', 'HTN-POS'};
  final routes = {for (final b in registry.boards.values) ...b.routes.keys};
  final cities = {for (final b in registry.boards.values) ...b.cities.keys};
  for (final path in docs) {
    test('$path: route and office tokens are canonical and real', () {
      final text = File(path).readAsStringSync();
      final bad = <String>[];
      // Lines that quote a non-canonical id as a counter-example say "rejects".
      final scanned =
          text.split('\n').where((l) => !l.contains('rejects')).join('\n');
      for (final m
          in RegExp(r'\b([A-Z]{3})-([A-Z]{3})\b').allMatches(scanned)) {
        final id = m.group(0)!;
        if (placeholders.contains(id)) continue;
        if (m.group(1)!.compareTo(m.group(2)!) >= 0) {
          bad.add('$id is not alphabetical');
        } else if (!routes.contains(id)) {
          bad.add('$id is not a route of any board');
        }
      }
      for (final m in RegExp(r'\b([A-Z]{3})#(?:a?\d+)\b').allMatches(text)) {
        if (!cities.contains(m.group(1)))
          bad.add('${m.group(0)}: unknown city');
      }
      expect(bad, isEmpty);
    });
  }
}
