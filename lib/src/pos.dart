/// HTN-POS: a one-line, lossless (for public information) position string.
library;

import 'syntax.dart';

/// One deployed promo plus its owner's committed trader. Not a collectible.
typedef RouteEffect = ({String route, String kind, int owner});

/// Thrown when an HTN-POS string is malformed.
class PosException implements FormatException {
  @override
  final String message;
  final int field;
  PosException(this.field, this.message);
  @override
  dynamic get source => null;
  @override
  int? get offset => null;
  @override
  String toString() => 'HTN-POS error in field $field: $message';
}

/// A piece on a space or in an office.
class PosPiece {
  final int seat;

  /// `t` or `m`.
  final String piece;

  /// Additional offices only: made with an Additional Post marker (`x`). Such
  /// an office was placed to the left of every office then in the city.
  final bool viaMarker;

  /// Additional offices only: made with the Green City permanent marker (`g`).
  /// Such an office was placed to the right of every office then in the city.
  final bool viaGreen;
  const PosPiece(this.seat, this.piece,
      {this.viaMarker = false, this.viaGreen = false});
  @override
  bool operator ==(Object o) =>
      o is PosPiece &&
      o.seat == seat &&
      o.piece == piece &&
      o.viaMarker == viaMarker &&
      o.viaGreen == viaGreen;
  @override
  int get hashCode => Object.hash(seat, piece, viaMarker, viaGreen);
  @override
  String toString() =>
      '$seat$piece${viaMarker ? 'x' : ''}${viaGreen ? 'g' : ''}';
}

/// Per-seat public state.
class PlayerPos {
  final int seat;
  final int traders;
  final int merchants;

  /// Levels of abilities A, P, B, K, L (1-based).
  final List<int> levels;
  final int vp;
  final int postGameVp;
  const PlayerPos(this.seat, this.traders, this.merchants, this.levels, this.vp,
      this.postGameVp);
  String encode() =>
      '$seat:${traders}t${merchants}m:${levels.join()}:$vp:$postGameVp';
}

/// A bonus marker held by a player.
class HeldMarker {
  final String marker;
  final bool used;
  const HeldMarker(this.marker, this.used);
  @override
  String toString() => '$marker${used ? '*' : ''}';
}

/// A full game position.
class Position {
  String board;
  int boardVersion;

  /// Subset of `MC`, `EF` in that order.
  List<String> modules;
  int turn;
  int seat;
  int actionsTaken;
  int bonusActions;
  int markersPlaced;
  int walesUsed;
  int scotlandUsed;
  bool londonUsed;
  bool walesFixedUsed;
  bool scotlandFixedUsed;

  /// Pending sub-step; `-` for none. See SPEC section 4.
  String pending;

  /// Drawn markers waiting to be placed, as `seat:kind` in draw order.
  List<String> queue;

  /// `LUB-HAM.2` -> piece.
  Map<String, PosPiece> spaces;

  /// `HAM#1` / `HAM#a1` -> piece.
  Map<String, PosPiece> offices;

  /// The offices of [city] from left to right, rebuilt from the position alone.
  ///
  /// Base offices `CITY#1..n` keep the board's order. Additional offices
  /// (`CITY#a1..`, numbered in creation order) are replayed in that order:
  /// an Additional Post office (`x`) goes to the far left, a Green City office
  /// (`g`) to the far right. Each entry is the address and the piece, or
  /// `null` for a vacant base office. [baseOffices] is the number of base
  /// offices on the board; by default the highest occupied one is used.
  List<(String, PosPiece?)> officeLine(String city, {int? baseOffices}) {
    var n = baseOffices ?? 0;
    final adds = <int>[];
    for (final k in offices.keys) {
      if (!k.startsWith('$city#')) continue;
      final slot = k.substring(city.length + 1);
      if (slot.startsWith('a')) {
        adds.add(int.parse(slot.substring(1)));
      } else if (baseOffices == null && int.parse(slot) > n) {
        n = int.parse(slot);
      }
    }
    adds.sort();
    final line = <(String, PosPiece?)>[
      for (var i = 1; i <= n; i++) ('$city#$i', offices['$city#$i'])
    ];
    for (final a in adds) {
      final x = offices['$city#a$a']!;
      if (x.viaGreen) {
        line.add(('$city#a$a', x));
      } else {
        line.insert(0, ('$city#a$a', x));
      }
    }
    return line;
  }

  /// The seat that controls [city]: most pieces in its offices; among tied
  /// seats, the one holding the rightmost office. `null` if the city is empty.
  int? controller(String city, {int? baseOffices}) {
    final line = officeLine(city, baseOffices: baseOffices);
    final count = <int, int>{};
    for (final (_, x) in line) {
      if (x != null) count[x.seat] = (count[x.seat] ?? 0) + 1;
    }
    if (count.isEmpty) return null;
    final best = count.values.reduce((a, b) => a > b ? a : b);
    for (final (_, x) in line.reversed) {
      if (x != null && count[x.seat] == best) return x.seat;
    }
    return null;
  }

  /// Prestige-city level -> seat.
  Map<int, int> prestige;

  /// East-west award rank -> seat.
  Map<int, int> eastWest;
  List<PlayerPos> players;

  /// Seat -> held markers.
  Map<int, List<HeldMarker>> held;

  /// Route -> marker (kind+colour) lying next to it.
  Map<String, String> boardMarkers;

  /// Multiple effects may share a route and owner.
  List<RouteEffect> effects;

  /// Silver marker kind -> number left in the hidden pile.
  Map<String, int> pile;
  List<String> favourDisplay;
  Map<int, List<String>> favourOwned;
  Map<int, String> missions;
  bool over;

  Position({
    required this.board,
    this.boardVersion = 1,
    this.modules = const [],
    required this.turn,
    required this.seat,
    this.actionsTaken = 0,
    this.bonusActions = 0,
    this.markersPlaced = 0,
    this.walesUsed = 0,
    this.scotlandUsed = 0,
    this.londonUsed = false,
    this.walesFixedUsed = false,
    this.scotlandFixedUsed = false,
    this.pending = '-',
    this.queue = const [],
    this.spaces = const {},
    this.offices = const {},
    this.prestige = const {},
    this.eastWest = const {},
    this.players = const [],
    this.held = const {},
    this.boardMarkers = const {},
    this.effects = const [],
    this.pile = const {},
    this.favourDisplay = const [],
    this.favourOwned = const {},
    this.missions = const {},
    this.over = false,
  });

  /// Encodes to the canonical single-line form.
  String encode() {
    final f = <String>[];
    f.add('$board@$boardVersion');
    f.add(modules.isEmpty ? '-' : modules.join('+'));
    f.add('$turn:$seat');
    final flags =
        '${londonUsed ? 'L' : ''}${walesFixedUsed ? 'W' : ''}${scotlandFixedUsed ? 'S' : ''}';
    f.add('a$actionsTaken+$bonusActions'
        'p$markersPlaced'
        'w$walesUsed'
        's$scotlandUsed$flags');
    f.add(pending);
    f.add(queue.isEmpty ? '-' : queue.join(','));
    // spaces grouped by route
    final byRoute = <String, Map<int, PosPiece>>{};
    for (final e in spaces.entries) {
      final sp = splitSpace(e.key);
      byRoute.putIfAbsent(sp.route, () => {})[sp.n] = e.value;
    }
    final routes = byRoute.keys.toList()..sort();
    f.add(routes.isEmpty
        ? '-'
        : routes.map((r) {
            final m = byRoute[r]!;
            final maxN = m.keys.reduce((a, b) => a > b ? a : b);
            final sb = StringBuffer();
            for (var i = 1; i <= maxN; i++) {
              final x = m[i];
              sb.write(x == null ? '.' : '${x.seat}${x.piece}');
            }
            return '$r=$sb';
          }).join(','));
    // offices grouped by city
    final byCity = <String, Map<String, PosPiece>>{};
    for (final e in offices.entries) {
      byCity.putIfAbsent(e.key.substring(0, 3), () => {})[e.key.substring(4)] =
          e.value;
    }
    final cities = byCity.keys.toList()..sort();
    f.add(cities.isEmpty
        ? '-'
        : cities.map((c) {
            final m = byCity[c]!;
            final slots =
                m.keys.where((k) => !k.startsWith('a')).map(int.parse).toList();
            final adds = m.keys
                .where((k) => k.startsWith('a'))
                .map((k) => int.parse(k.substring(1)))
                .toList()
              ..sort();
            final sb = StringBuffer('$c=');
            final maxS =
                slots.isEmpty ? 0 : slots.reduce((a, b) => a > b ? a : b);
            for (var i = 1; i <= maxS; i++) {
              final x = m['$i'];
              sb.write(x == null ? '.' : '${x.seat}${x.piece}');
            }
            if (adds.isNotEmpty) {
              if (adds.first != 1 || adds.last != adds.length) {
                throw StateError(
                    'additional offices of $c are not numbered 1..n');
              }
              for (final n in adds) {
                final x = m['a$n']!;
                if (x.viaMarker == x.viaGreen) {
                  throw StateError('additional office $c#a$n needs exactly one '
                      'origin (Additional Post or Green City)');
                }
              }
              sb.write('+${adds.map((n) => m['a$n']!.toString()).join(',')}');
            }
            return sb.toString();
          }).join(','));
    f.add(prestige.isEmpty
        ? '-'
        : (prestige.keys.toList()..sort())
            .map((l) => '$l:${prestige[l]}')
            .join(','));
    f.add(eastWest.isEmpty
        ? '-'
        : (eastWest.keys.toList()..sort())
            .map((l) => '$l:${eastWest[l]}')
            .join(','));
    f.add(players.map((p) => p.encode()).join(';'));
    final seats = players.map((p) => p.seat).toList();
    f.add(seats.map((s) {
      final hs = held[s] ?? const [];
      return '$s=${hs.isEmpty ? '-' : hs.map((h) => h.toString()).join(',')}';
    }).join(';'));
    final bm = [
      for (final e in boardMarkers.entries) '${e.key}=${e.value}',
      for (final e in effects) '${e.route}=${e.kind}${e.owner}',
    ]..sort();
    f.add(bm.isEmpty ? '-' : bm.join(','));
    final counts = writeSilverCounts(pile);
    f.add(counts.isEmpty ? '-' : counts);
    final disp = favourDisplay.isEmpty ? '-' : favourDisplay.join(',');
    final own = seats.map((s) {
      final t = favourOwned[s] ?? const [];
      return '$s=${t.isEmpty ? '-' : t.join(',')}';
    }).join(';');
    f.add('$disp|$own');
    final ms = missions.keys.toList()..sort();
    f.add(ms.isEmpty ? '-' : ms.map((s) => '$s=${missions[s]}').join(';'));
    f.add(over ? 'o' : 'p');
    return f.join(' ');
  }

  /// Decodes a string produced by [encode]. Throws [PosException].
  static Position decode(String text) {
    final f = text.trim().split(RegExp(r' +'));
    if (f.length != 17) {
      throw PosException(f.length < 17 ? f.length : 17,
          'expected 17 fields, found ${f.length}');
    }
    PosException err(int i, String m) => PosException(i + 1, m);
    final bm = RegExp(r'^([A-Z0-9-]+)@([0-9]+)$').firstMatch(f[0]);
    if (bm == null) throw err(0, 'expected BOARD@VERSION');
    final modules = f[1] == '-' ? <String>[] : f[1].split('+');
    for (final m in modules) {
      if (m != 'MC' && m != 'EF') throw err(1, 'unknown module $m');
    }
    final tm = RegExp(r'^([0-9]+):([0-5])$').firstMatch(f[2]);
    if (tm == null) throw err(2, 'expected TURN:SEAT');
    final am =
        RegExp(r'^a([0-9]+)\+([0-9]+)p([0-9]+)w([0-9]+)s([0-9]+)(L?)(W?)(S?)$')
            .firstMatch(f[3]);
    if (am == null) throw err(3, 'expected a<n>+<n>p<n>w<n>s<n>[LWS]');
    final pending = f[4];
    if (pending != '-' && !RegExp(r'^[DMKTW][^ ]*$').hasMatch(pending)) {
      throw err(4, 'malformed pending sub-step');
    }
    if (pending.startsWith('D') &&
        !RegExp('^D[1-5]:$routePat:[tm]:[up]:[0-9]+\$').hasMatch(pending)) {
      throw err(4, 'malformed pending displacement');
    }
    // Route ids are city codes in alphabetical order (SPEC 2.1); reject any
    // route-shaped token in the route-bearing fields that is not.
    for (final i in [4, 6, 12]) {
      for (final m in RegExp('([A-Z]{3})-([A-Z]{3})').allMatches(f[i])) {
        if (m.group(1)!.compareTo(m.group(2)!) >= 0) {
          throw err(
              i,
              'route ${m.group(0)} is not canonical (city codes must be alphabetical: '
              '${m.group(2)}-${m.group(1)})');
        }
      }
    }
    final queue = f[5] == '-' ? <String>[] : f[5].split(',');
    for (final q in queue) {
      if (!RegExp(r'^[1-5]:(?:[A-Z0-9]{2}|\?\?)$').hasMatch(q))
        throw err(5, 'bad queue entry $q');
    }
    final spaces = <String, PosPiece>{};
    if (f[6] != '-') {
      for (final e in f[6].split(',')) {
        final m = RegExp('^($routePat)=((?:\\.|[1-5][tm])+)\$').firstMatch(e);
        if (m == null) throw err(6, 'bad route entry $e');
        var n = 0;
        for (final c in RegExp(r'\.|[1-5][tm]').allMatches(m.group(2)!)) {
          n++;
          final g = c.group(0)!;
          if (g != '.')
            spaces['${m.group(1)}.$n'] = PosPiece(int.parse(g[0]), g[1]);
        }
      }
    }
    final offices = <String, PosPiece>{};
    if (f[7] != '-') {
      final re = RegExp(
          r'([A-Z]{3})=((?:\.|[1-5][tm])*)(?:\+((?:[1-5][tm][xg])(?:,[1-5][tm][xg])*))?(?=,[A-Z]{3}=|$)');
      var pos = 0;
      final s7 = f[7];
      while (pos < s7.length) {
        final m = re.matchAsPrefix(s7, pos);
        if (m == null)
          throw err(7, 'bad office entry near "${s7.substring(pos)}"');
        var n = 0;
        for (final c in RegExp(r'\.|[1-5][tm]').allMatches(m.group(2)!)) {
          n++;
          final g = c.group(0)!;
          if (g != '.')
            offices['${m.group(1)}#$n'] = PosPiece(int.parse(g[0]), g[1]);
        }
        if (m.group(3) != null) {
          var k = 0;
          for (final a in m.group(3)!.split(',')) {
            k++;
            offices['${m.group(1)}#a$k'] = PosPiece(int.parse(a[0]), a[1],
                viaMarker: a.endsWith('x'), viaGreen: a.endsWith('g'));
          }
        }
        pos = m.end;
        if (pos < s7.length) pos++; // comma
      }
    }
    Map<int, int> intMap(int i) {
      final r = <int, int>{};
      if (f[i] == '-') return r;
      for (final e in f[i].split(',')) {
        final m = RegExp(r'^([0-9]+):([0-5])$').firstMatch(e);
        if (m == null) throw err(i, 'bad entry $e');
        r[int.parse(m.group(1)!)] = int.parse(m.group(2)!);
      }
      return r;
    }

    final prestige = intMap(8);
    final eastWest = intMap(9);
    final players = <PlayerPos>[];
    for (final e in f[10].split(';')) {
      final m =
          RegExp(r'^([1-5]):([0-9]+)t([0-9]+)m:([0-9]{5}):([0-9]+):([0-9]+)$')
              .firstMatch(e);
      if (m == null) throw err(10, 'bad player entry $e');
      players.add(PlayerPos(
          int.parse(m.group(1)!),
          int.parse(m.group(2)!),
          int.parse(m.group(3)!),
          m.group(4)!.split('').map(int.parse).toList(),
          int.parse(m.group(5)!),
          int.parse(m.group(6)!)));
    }
    final held = <int, List<HeldMarker>>{};
    for (final e in f[11].split(';')) {
      final m = RegExp(r'^([1-5])=(.+)$').firstMatch(e);
      if (m == null) throw err(11, 'bad held entry $e');
      if (held.containsKey(int.parse(m[1]!)))
        throw err(11, 'duplicate held seat $e');
      final list = <HeldMarker>[];
      if (m.group(2) != '-') {
        for (final h in m.group(2)!.split(',')) {
          final used = h.endsWith('*');
          final mk = used ? h.substring(0, h.length - 1) : h;
          if (!isMarker(mk)) throw err(11, 'bad marker $h');
          list.add(HeldMarker(mk, used));
        }
      }
      held[int.parse(m.group(1)!)] = list;
    }
    final boardMarkers = <String, String>{};
    final effects = <RouteEffect>[];
    if (f[12] != '-') {
      for (final e in f[12].split(',')) {
        final effect = RegExp('^($routePat)=(TR|BL)([1-5])\$').firstMatch(e);
        if (effect != null) {
          effects.add((
            route: effect[1]!,
            kind: effect[2]!,
            owner: int.parse(effect[3]!)
          ));
          continue;
        }
        final m = RegExp('^($routePat)=([A-Z0-9]{2}[gs])\$').firstMatch(e);
        if (m == null || !isMarker(m[2]!)) throw err(12, 'bad board marker $e');
        if (boardMarkers.containsKey(m[1]))
          throw err(12, 'duplicate collectible $e');
        boardMarkers[m.group(1)!] = m.group(2)!;
      }
    }
    final Map<String, int> pile;
    try {
      pile = f[13] == '-' ? {} : parseSilverCounts(f[13]);
    } on FormatException catch (e) {
      throw err(13, e.message);
    }
    final fv = f[14].split('|');
    if (fv.length != 2) throw err(14, 'expected DISPLAY|OWNED');
    final favourDisplay = fv[0] == '-' ? <String>[] : fv[0].split(',');
    final favourOwned = <int, List<String>>{};
    for (final e in fv[1].split(';')) {
      final m = RegExp(r'^([1-5])=(.+)$').firstMatch(e);
      if (m == null) throw err(14, 'bad owned entry $e');
      favourOwned[int.parse(m.group(1)!)] =
          m.group(2) == '-' ? <String>[] : m.group(2)!.split(',');
    }
    final missions = <int, String>{};
    if (f[15] != '-') {
      for (final e in f[15].split(';')) {
        final m = RegExp(r'^([1-5])=(M[1-9])$').firstMatch(e);
        if (m == null) throw err(15, 'bad mission entry $e');
        final seat = int.parse(m.group(1)!);
        if (missions.containsKey(seat))
          throw err(15, 'duplicate mission seat $seat');
        missions[seat] = m.group(2)!;
      }
    }
    if (f[16] != 'p' && f[16] != 'o') throw err(16, 'expected p or o');
    return Position(
      board: bm.group(1)!,
      boardVersion: int.parse(bm.group(2)!),
      modules: modules,
      turn: int.parse(tm.group(1)!),
      seat: int.parse(tm.group(2)!),
      actionsTaken: int.parse(am.group(1)!),
      bonusActions: int.parse(am.group(2)!),
      markersPlaced: int.parse(am.group(3)!),
      walesUsed: int.parse(am.group(4)!),
      scotlandUsed: int.parse(am.group(5)!),
      londonUsed: am.group(6) == 'L',
      walesFixedUsed: am.group(7) == 'W',
      scotlandFixedUsed: am.group(8) == 'S',
      pending: pending,
      queue: queue,
      spaces: spaces,
      offices: offices,
      prestige: prestige,
      eastWest: eastWest,
      players: players,
      held: held,
      boardMarkers: boardMarkers,
      effects: effects,
      pile: pile,
      favourDisplay: favourDisplay,
      favourOwned: favourOwned,
      missions: missions,
      over: f[16] == 'o',
    );
  }
}
