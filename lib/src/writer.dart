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
  'SilverPool',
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

String _escape(String v) => v.replaceAll(r'\', r'\\').replaceAll('"', r'\"');

/// Writes [r] in canonical form: LF line endings, one turn per line, single
/// spaces, canonical header order, comments and annotations removed unless
/// [keepCommentary] is true. Ends with a newline.
String writeRecord(GameRecord r, {bool keepCommentary = false}) {
  final b = StringBuffer();
  final known = {for (final h in r.headers) h.tag: h};
  final extras = r.headers
      .map((h) => h.tag)
      .where((t) => !canonicalHeaderOrder.contains(t))
      .toList()
    ..sort();
  for (final t in [...canonicalHeaderOrder, ...extras]) {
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
      return 'P${it.piece} ${it.space}${it.pay == null ? '' : ' [BP=${it.pay}]'}';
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
      return 'F ${it.tile}[${it.markers.join(',')}]';
    case Response():
      final parts = [
        for (final s in it.steps)
          switch (s.kind) {
            'R' => 'R${s.piece} ${s.space}',
            'I' => 'IT${s.piece ?? '-'}',
            'T' => 'TR${s.piece ?? '-'}',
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
    case 'SilverPool':
      try {
        return writeSilverCounts(parseSilverCounts(value));
      } on FormatException {
        return value; // Keep malformed input visible to the validator.
      }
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
