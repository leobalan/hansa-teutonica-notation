import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'model.dart';
import 'pos.dart';
import 'syntax.dart';

/// The canonical header order. Unknown tags follow, sorted alphabetically.
const canonicalHeaderOrder = [
  'Spec',
  'Board',
  'BoardVersion',
  'Players',
  'Modules',
  'Ruleset',
  'StartSeat',
  'Markers',
  'Missions',
  'Favours',
  'Position',
  'Event',
  'Site',
  'Date',
  'Seat1',
  'Seat2',
  'Seat3',
  'Seat4',
  'Seat5',
  'Colours',
  'Clock',
  'Result',
];

const _identifiedHeaderOrder = [...canonicalHeaderOrder, 'GameId', 'Checksum'];

String _escape(String v) => v.replaceAll(r'\', r'\\').replaceAll('"', r'\"');

/// Writes [r] in canonical form: LF line endings, one turn per line, single
/// spaces, canonical header order, comments and annotations removed unless
/// [keepCommentary] is true. Ends with a newline.
String writeRecord(GameRecord r, {bool keepCommentary = false}) {
  final b = StringBuffer();
  final known = {for (final h in r.headers) h.tag: h};
  final order = usesIdentityHeaderOrder(r.header('Spec'))
      ? _identifiedHeaderOrder
      : canonicalHeaderOrder;
  final extras = r.headers
      .map((h) => h.tag)
      .where((t) => !order.contains(t))
      .toList()
    ..sort();
  for (final t in [...order, ...extras]) {
    final h = known[t];
    if (h != null) b.writeln('[$t "${_escape(_canonicalValue(t, h.value))}"]');
  }
  b.writeln();
  if (keepCommentary) {
    for (final c in r.leadingComments) {
      b.writeln('{${c.replaceAll('}', ')')}}');
    }
  }
  for (final t in r.turns) {
    b.write('${t.number}. ${t.seat}:');
    for (final it in t.items) {
      final s = writeItem(it, keepCommentary: keepCommentary);
      if (s.isNotEmpty) b.write(' $s');
    }
    b.writeln();
  }
  return b.toString();
}

/// Computes the declared checksum value, including all headers except
/// Checksum, over the canonical record without commentary.
String recordChecksum(GameRecord record) {
  final unsigned = GameRecord(
      record.headers.where((h) => h.tag != 'Checksum').toList(), record.turns);
  return 'sha256:${sha256.convert(utf8.encode(writeRecord(unsigned)))}';
}

/// Explicitly prepares a 0.2 export. The caller owns and persists [gameId];
/// this API never assigns an ID or silently replaces an existing one.
///
/// An existing checksum is recalculated. Ordinary [writeRecord] preserves it
/// so formatting an edited record does not silently approve those edits.
GameRecord stampRecord(GameRecord record, {required String gameId}) {
  final spec = record.header('Spec');
  if (!supportedRecordSpecs.contains(spec)) {
    throw FormatException('Cannot stamp a record written for Spec "$spec"');
  }
  if (!gameIdRe.hasMatch(gameId)) {
    throw const FormatException('GameId must have the form source:id');
  }
  final oldId = record.header('GameId');
  if (oldId != null && oldId != gameId) {
    throw const FormatException('Cannot replace an existing GameId');
  }
  final headers = [
    const Header('Spec', identifiedRecordSpec),
    for (final h in record.headers)
      if (h.tag != 'Spec' && h.tag != 'GameId' && h.tag != 'Checksum') h,
    Header('GameId', gameId),
  ];
  final unsigned = GameRecord(headers, record.turns,
      leadingComments: record.leadingComments);
  return GameRecord(
    [...headers, Header('Checksum', recordChecksum(unsigned))],
    record.turns,
    leadingComments: record.leadingComments,
  );
}

/// Writes one item (no leading space).
String writeItem(Item it, {bool keepCommentary = false}) {
  if (it is Comment) {
    return keepCommentary ? '{${it.text.replaceAll('}', ')')}}' : '';
  }
  final s = _item(it);
  return keepCommentary && it.note != null ? '$s${it.note}' : s;
}

String _args(List<String> a) => a.isEmpty ? '' : '[${a.join(',')}]';

String _item(Item it) {
  switch (it) {
    case Comment():
      return '';
    case Income():
      final t = it.traders > 0 ? '${it.traders}t' : '';
      final m = it.merchants > 0 ? '${it.merchants}m' : '';
      return 'I$t$m';
    case Place():
      return 'P${it.piece} ${it.space}';
    case Displace():
      return 'D${it.piece} ${it.space} -${it.pay}';
    case Move():
      return 'M ${it.steps.join(' ')}';
    case RouteAction():
      final b = StringBuffer('C ${it.route}');
      if (it.reward != null) b.write(' ${it.reward}');
      if (it.draw != null) b.write(' =${it.draw}');
      if (it.permanent != null) {
        b.write(' +${it.permanent!.code}${_args(it.permanent!.args)}');
      }
      return b.toString();
    case Bonus():
      return 'B ${it.marker}${_args(it.args)}';
    case Favour():
      final payment = it.markers.toList()..sort();
      return 'F ${it.tile}[${payment.join(',')}]';
    case Response():
      final parts = [
        for (final s in it.steps)
          switch (s.kind) {
            'R' => 'R${s.piece} ${s.space}',
            'I' => 'IT${s.piece ?? '-'}',
            'A' =>
              'A${s.piece} ${s.space}${s.from != null ? '<${s.from}' : ''}',
            _ => 'A-',
          },
      ];
      return '(${it.seat}:${parts.isEmpty ? '' : ' ${parts.join(' ')}'})';
    case MarkerPlace():
      return '*${it.route}';
  }
}

/// Normalises list-valued headers: single spaces, and `Markers` sorted by
/// route, `Missions` sorted by seat. `Favours` keeps its (display) order.
String _canonicalValue(String tag, String value) {
  final parts = value.trim().split(RegExp(r'\s+'));
  switch (tag) {
    case 'Markers':
    case 'Missions':
      return (parts..sort()).join(' ');
    case 'Favours':
      return parts.join(' ');
    case 'Position':
      // Re-encoded so one position has one spelling; a malformed one is kept
      // as written for the validator to report.
      try {
        return Position.decode(parts.join(' ')).encode();
      } on PosException {
        return value;
      }
  }
  return value;
}
