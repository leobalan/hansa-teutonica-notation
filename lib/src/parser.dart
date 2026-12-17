import 'errors.dart';
import 'model.dart';
import 'syntax.dart';

/// Parses HTN text into a [GameRecord]. Throws [HtnParseException] with a
/// 1-based line and column on the first syntax error.
GameRecord parseRecord(String text) => _Parser(text).parse();

class _Parser {
  final String s;
  int p = 0;
  final List<int> _lineStarts = [0];
  _Parser(this.s) {
    for (var i = 0; i < s.length; i++) {
      if (s.codeUnitAt(i) == 10) _lineStarts.add(i + 1);
    }
  }

  (int, int) lc(int offset) {
    var lo = 0, hi = _lineStarts.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_lineStarts[mid] <= offset) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return (lo + 1, offset - _lineStarts[lo] + 1);
  }

  Never fail(String msg, [int? at]) {
    final (l, c) = lc(at ?? p);
    throw HtnParseException(msg, l, c);
  }

  bool get eof => p >= s.length;
  String get ch => s[p];

  void skipWs() {
    while (!eof) {
      final c = s.codeUnitAt(p);
      if (c == 32 || c == 9 || c == 10 || c == 13 || c == 0xFEFF) {
        p++;
      } else {
        break;
      }
    }
  }

  /// Skips spaces/tabs only (not newlines).
  void skipBlanks() {
    while (!eof && (s.codeUnitAt(p) == 32 || s.codeUnitAt(p) == 9)) {
      p++;
    }
  }

  Match? match(RegExp re) => re.matchAsPrefix(s, p);

  static final _headerRe =
      RegExp(r'\[([A-Za-z][A-Za-z0-9]*) "((?:[^"\\\n]|\\["\\])*)"\]');
  static final _turnRe = RegExp(r'([0-9]+)\.[ \t]+([1-5]):');

  GameRecord parse() {
    final headers = <Header>[];
    final leading = <String>[];
    final seenTags = <String>{};
    while (true) {
      skipWs();
      if (eof) break;
      if (ch == '[') {
        final m = match(_headerRe);
        if (m == null) fail('malformed header, expected [Tag "value"]');
        final tag = m.group(1)!;
        if (!seenTags.add(tag)) fail('duplicate header tag $tag');
        final value = m
            .group(2)!
            .replaceAllMapped(RegExp(r'\\(["\\])'), (x) => x.group(1)!);
        if (tag == 'Spec') {
          final version = htnSpecVersionRe.firstMatch(value);
          if (version == null) fail('invalid Spec version "$value"', p);
          if (version[1] != '0') fail('unsupported Spec "$value"', p);
        }
        headers.add(Header(tag, value));
        p = m.end;
      } else {
        break;
      }
    }
    final turns = <Turn>[];
    Turn? cur;
    while (true) {
      skipWs();
      if (eof) break;
      final c = ch;
      if (c == '{' || c == ';') {
        final cm = readComment();
        if (cur == null) {
          leading.add(cm.text);
        } else {
          cur.items.add(cm);
        }
        continue;
      }
      final tm = match(_turnRe);
      if (tm != null) {
        final (l, col) = lc(p);
        final n = int.parse(tm.group(1)!);
        cur = Turn(n, int.parse(tm.group(2)!), [], line: l, col: col);
        turns.add(cur);
        p = tm.end;
        continue;
      }
      if (cur == null) {
        fail('expected a turn like "1. 2:" but found "${_snippet()}"');
      }
      final start = p;
      final item = parseItem();
      final (l, col) = lc(start);
      item
        ..line = l
        ..col = col;
      for (final a in annotations) {
        if (s.startsWith(a, p)) {
          item.note = a;
          p += a.length;
          break;
        }
      }
      cur.items.add(item);
      if (!eof &&
          !_isSep(s.codeUnitAt(p)) &&
          ch != '(' &&
          ch != '{' &&
          ch != ';') {
        fail('unexpected "${_snippet()}" after item');
      }
    }
    return GameRecord(headers, turns, leadingComments: leading);
  }

  bool _isSep(int c) => c == 32 || c == 9 || c == 10 || c == 13;

  String _snippet() {
    final end = p + 12 > s.length ? s.length : p + 12;
    return s.substring(p, end).split('\n').first;
  }

  Comment readComment() {
    if (ch == ';') {
      final nl = s.indexOf('\n', p);
      final end = nl < 0 ? s.length : nl;
      final text = s.substring(p + 1, end).trim();
      p = end;
      return Comment(text);
    }
    final close = s.indexOf('}', p);
    if (close < 0) fail('unterminated comment, missing }');
    final text = s.substring(p + 1, close).trim();
    p = close + 1;
    return Comment(text);
  }

  static final _incomeRe = RegExp(r'I((?:[0-9]+[tm])*)');
  static final _placeRe =
      RegExp(r'P([tm]) +(' + spacePat + r')(?: +\[BP=([tm]{1,2})\])?');
  static final _displaceRe = RegExp('D([tm]) +($spacePat) +-([tm]{1,2})');
  static final _stepRe = RegExp('($spacePat)(<>|>)($spacePat)');
  static final _routeRe = RegExp('C +($routePat)');
  static final _bonusRe = RegExp(r'B +([A-Z][A-Z0-9][gs])');
  static final _favourRe = RegExp(r'F +([A-Z]{2})\[([^\]]*)\]');
  static final _markerPlaceRe = RegExp('\\*($routePat)');

  Item parseItem() {
    switch (ch) {
      case 'I':
        final m = match(_incomeRe)!;
        var t = 0, mm = 0;
        var seenT = false, seenM = false;
        for (final g in RegExp(r'([0-9]+)([tm])').allMatches(m.group(1)!)) {
          final n = int.parse(g.group(1)!);
          if (g.group(2) == 't') {
            if (seenT) fail('duplicate trader count in income');
            seenT = true;
            t = n;
          } else {
            if (seenM) fail('duplicate merchant count in income');
            seenM = true;
            mm = n;
          }
        }
        p = m.end;
        return Income(t, mm);
      case 'P':
        final m = match(_placeRe);
        if (m == null) fail('expected "P<t|m> <space>", e.g. Pt LUB-HAM.2');
        p = m.end;
        return Place(m.group(1)!, m.group(2)!, pay: m.group(3));
      case 'D':
        final m = match(_displaceRe);
        if (m == null) {
          fail('expected "D<t|m> <space> -<pay>", e.g. Dt LUB-HAM.2 -t');
        }
        p = m.end;
        return Displace(m.group(1)!, m.group(2)!, m.group(3)!);
      case 'M':
        p++;
        final steps = parseSteps(required: true);
        return Move(steps);
      case 'C':
        return parseRoute();
      case 'B':
        final m = match(_bonusRe);
        if (m == null) fail('expected "B <marker>", e.g. B A3s');
        final marker = m.group(1)!;
        if (!isMarker(marker)) fail('unknown bonus marker "$marker"', p + 2);
        p = m.end;
        final args = parseBracketArgs();
        checkBonusArgs(
            marker.substring(0, 2), args, markerKinds, 'bonus marker $marker');
        return Bonus(marker, args);
      case 'F':
        final m = match(_favourRe);
        if (m == null)
          fail('expected "F <tile>[<marker>,<marker>]", e.g. F DA[EXs,A3s]');
        final tile = m.group(1)!;
        if (!favourTiles.contains(tile))
          fail('unknown favour tile "$tile"', p + 2);
        final ms = m.group(2)!.split(',');
        if (ms.length != 2 || !ms.every(isMarker)) {
          fail('a favour needs exactly two markers, e.g. [EXs,A3s]', p);
        }
        p = m.end;
        return Favour(tile, ms);
      case '(':
        return parseResponse();
      case '*':
        final m = match(_markerPlaceRe);
        if (m == null) fail('expected "*<route>", e.g. *GOS-HIL');
        p = m.end;
        return MarkerPlace(m.group(1)!);
    }
    fail('unexpected "${_snippet()}"');
  }

  List<Step> parseSteps({required bool required}) {
    final steps = <Step>[];
    while (true) {
      final save = p;
      skipBlanks();
      final m = match(_stepRe);
      if (m == null) {
        p = save;
        break;
      }
      steps.add(Step(m.group(1)!, m.group(3)!, m.group(2) == '<>'));
      p = m.end;
    }
    if (required && steps.isEmpty) {
      fail('expected at least one step like "LUB-HAM.1>LUB-HAM.2"');
    }
    return steps;
  }

  Item parseRoute() {
    final m = match(_routeRe);
    if (m == null) fail('expected "C <route>", e.g. C LUB-HAM');
    p = m.end;
    Reward? reward;
    String? draw;
    Permanent? perm;
    while (true) {
      final save = p;
      skipBlanks();
      if (eof) {
        p = save;
        break;
      }
      final c = ch;
      if (c == '>' || c == '^' || c == r'$') {
        if (reward != null) fail('a route has at most one reward');
        if (draw != null || perm != null)
          fail('reward must come before = and +');
        reward = parseReward();
      } else if (c == '=') {
        if (draw != null) fail('duplicate draw');
        if (perm != null) fail('draw must come before the + permanent marker');
        final dm = match(RegExp('=([A-Z0-9]{2})'));
        if (dm == null || !markerKinds.contains(dm.group(1))) {
          fail('expected "=<kind>", e.g. =EX');
        }
        draw = dm.group(1);
        p = dm.end;
      } else if (c == '+') {
        if (perm != null) fail('duplicate permanent marker');
        final pm = match(RegExp('\\+([A-Z0-9]{2})'));
        if (pm == null || !permanentCodes.contains(pm.group(1))) {
          fail(
              'unknown permanent marker, expected one of ${permanentCodes.join(' ')}');
        }
        final code = pm.group(1)!;
        p = pm.end;
        final args = parseBracketArgs();
        checkBonusArgs(code, args, permanentCodes, 'permanent marker +$code');
        perm = Permanent(code, args);
      } else {
        p = save;
        break;
      }
    }
    return RouteAction(m.group(1)!, reward, draw, perm);
  }

  Reward parseReward() {
    Match? m;
    if ((m = RegExp('>>($cityPat):([tm]):([gs])').matchAsPrefix(s, p)) !=
        null) {
      p = m!.end;
      return Reward.extraOffice(m.group(1)!, m.group(2)!, m.group(3)!);
    }
    if ((m = RegExp('>($cityPat)').matchAsPrefix(s, p)) != null) {
      p = m!.end;
      return Reward.office(m.group(1)!);
    }
    if ((m = RegExp('\\^([ABKLP])@($cityPat)').matchAsPrefix(s, p)) != null) {
      p = m!.end;
      return Reward.upgrade(m.group(1)!, m.group(2)!);
    }
    if ((m = RegExp(r'\$([1-9][0-9]*)').matchAsPrefix(s, p)) != null) {
      p = m!.end;
      return Reward.prestige(int.parse(m.group(1)!));
    }
    fail('malformed reward; expected >CITY, >>CITY:t:s, ^K@CITY or \$N');
  }

  /// Parses an optional `[a,b,c]` immediately after a token.
  List<String> parseBracketArgs() {
    if (eof || ch != '[') return const [];
    final close = s.indexOf(']', p);
    if (close < 0) fail('unterminated [ ... ]');
    final inner = s.substring(p + 1, close);
    if (inner.contains('\n')) fail('arguments must not span lines');
    p = close + 1;
    return inner.isEmpty ? <String>[] : inner.split(',');
  }

  static final _stepArg = RegExp('^$spacePat(<>|>)$spacePat\$');
  static final _placeArg = RegExp('^[tm]@$spacePat(?:<$spacePat)?\$');
  static final _pickArg = RegExp('^-$spacePat\$');
  static final _dropArg = RegExp('^\\+$spacePat<$spacePat\$');

  /// Validates the bracket arguments of a marker. [code] is the 2-char kind
  /// or permanent code.
  void checkBonusArgs(
      String code, List<String> args, Set<String> universe, String what) {
    void bad(String why) => fail('$what: $why');
    switch (code) {
      case 'A3':
      case 'A4':
      case 'DP':
      case 'AP':
        if (args.isNotEmpty) bad('takes no arguments');
      case 'DV':
        if (args.length != 1 || !abilities.contains(args[0])) {
          bad('expects one ability letter, e.g. [K]');
        }
      case 'EX':
        if (args.length != 2 || !args.every(officeRe.hasMatch)) {
          bad('expects two offices, e.g. [HAM#1,HAM#2]');
        }
      case 'XB':
        if (args.length != 2 ||
            !RegExp(r'^[1-5]$').hasMatch(args.first) ||
            !isMarker(args.last)) {
          bad('expects a seat and a used marker, e.g. [2,A3s]');
        }
      case 'TR':
      case 'BL':
        if (args.length != 1 || !routeRe.hasMatch(args.single)) {
          bad('expects one route, e.g. [HAM-LUB]');
        }
      case 'M3':
        if (args.isEmpty ||
            !args.every((a) => _pickArg.hasMatch(a) || _dropArg.hasMatch(a))) {
          bad('expects pick-ups "-SPACE" and drops "+SPACE<SPACE"');
        }
      case 'M2':
        if (!args.every(_stepArg.hasMatch))
          bad('expects steps like A.1>B.2 or A.1<>B.2');
      case 'P2':
      case 'PW':
        if (args.length > 2 || !args.every(_placeArg.hasMatch)) {
          bad('expects up to two placements like t@LUB-HAM.1');
        }
        if (code == 'P2' && args.any((a) => a.contains('<'))) {
          bad('uses pieces from the claimed route, not an explicit board source');
        }
      case 'GC':
        if (args.length != 1 || !RegExp('^$cityPat:[tm]\$').hasMatch(args[0])) {
          bad('expects one [CITY:piece]');
        }
      default:
        bad('unknown code');
    }
  }

  static final _respStepRe = RegExp(
      '(?:R([tm]) +($spacePat))|(?:A([tm]) +($spacePat)(?:<($spacePat))?)|(A-)|(?:IT([tm-]))');

  Item parseResponse() {
    final open = p;
    final m = RegExp(r'\(([1-5]):').matchAsPrefix(s, p);
    if (m == null) fail('expected "(<seat>: ...)"');
    p = m.end;
    skipBlanks();
    final tribute = match(RegExp(r'TR([tm]{1,2}|-)[ \t]*\)'));
    if (tribute != null) {
      p = tribute.end;
      return Response(int.parse(m[1]!),
          [RespStep('T', tribute[1] == '-' ? null : tribute[1], null, null)]);
    }
    final steps = <RespStep>[];
    while (true) {
      skipBlanks();
      if (eof) fail('unterminated response, missing )', open);
      if (ch == ')') {
        if (steps.isEmpty) fail('a response needs at least one step');
        p++;
        break;
      }
      final r = match(_respStepRe);
      if (r == null)
        fail(
            'expected "Rt SPACE", "At SPACE[<SPACE]", "A-", "ITt", "ITm", "IT-" or ")"');
      if (r.group(7) != null) {
        final c = r.group(7)!;
        steps.add(RespStep('I', c == '-' ? null : c, null, null));
      } else if (r.group(6) != null) {
        steps.add(const RespStep('-', null, null, null));
      } else if (r.group(1) != null) {
        steps.add(RespStep('R', r.group(1), r.group(2), null));
      } else {
        steps.add(RespStep('A', r.group(3), r.group(4), r.group(5)));
      }
      p = r.end;
    }
    if (steps.any((x) => x.kind == 'I') && steps.length != 1) {
      fail('an Income favour response has exactly one step: ITt, ITm or IT-',
          open);
    }
    return Response(int.parse(m.group(1)!), steps);
  }
}
