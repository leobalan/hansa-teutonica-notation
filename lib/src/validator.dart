import 'board.dart';
import 'model.dart';
import 'pos.dart';
import 'syntax.dart';

enum Severity { error, warning }

/// One finding of the structural validator.
class Diagnostic {
  final Severity severity;
  final String message;
  final int line;
  final int col;
  const Diagnostic(this.severity, this.message, this.line, this.col);
  @override
  String toString() =>
      '${line == 0 ? '-' : '$line:$col'}: ${severity.name}: $message';
}

/// Structural validation of a parsed record against its board.
///
/// This checks everything that can be decided without simulating the game:
/// headers, seat rotation, existence of every route/space/office/city,
/// module gating, board-specific token rules, and local consistency of
/// draws and marker placements. It does not check legality of moves (that
/// would need a rules engine); see SPEC.md section 1.
List<Diagnostic> validateRecord(GameRecord r, BoardRegistry registry) {
  final out = <Diagnostic>[];
  void err(String m, [int line = 0, int col = 0]) =>
      out.add(Diagnostic(Severity.error, m, line, col));
  void warn(String m, [int line = 0, int col = 0]) =>
      out.add(Diagnostic(Severity.warning, m, line, col));

  final spec = r.header('Spec');
  if (spec == null) {
    err('missing [Spec] header');
  } else if (!spec.startsWith('0.')) {
    err('unsupported Spec "$spec" (this validator implements 0.x)');
  }
  final boardId = r.header('Board');
  if (boardId == null) {
    err('missing [Board] header');
    return out;
  }
  final board = registry[boardId];
  if (board == null) {
    err('unknown board "$boardId"');
    return out;
  }
  final bv = r.header('BoardVersion');
  if (bv != null && int.tryParse(bv) != board.version) {
    err('BoardVersion $bv does not match the loaded board version ${board.version}');
  }
  final players = int.tryParse(r.header('Players') ?? '');
  if (players == null) {
    err('missing or malformed [Players] header');
    return out;
  }
  if (!board.playerCounts.contains(players)) {
    err('board $boardId does not support $players players '
        '(supports ${board.playerCounts.join(', ')})');
  }
  final mods = r.header('Modules') ?? '-';
  final modSet = <String>{};
  if (mods != '-') {
    for (final m in mods.split('+')) {
      if (m != 'MC' && m != 'EF') err('unknown module "$m"');
      modSet.add(m);
    }
  }
  final startSeat = int.tryParse(r.header('StartSeat') ?? '1') ?? 0;
  if (startSeat < 1 || startSeat > players) err('StartSeat out of range');
  for (var i = 1; i <= 5; i++) {
    if (r.header('Seat$i') != null && i > players)
      err('Seat$i header but only $players players');
  }

  final markers = r.header('Markers');
  if (markers == null) {
    err('missing [Markers] header (starting gold markers)');
  } else {
    final seen = <String>{};
    for (final p in markers.split(' ').where((s) => s.isNotEmpty)) {
      final i = p.indexOf('=');
      if (i < 0 || !isMarker(p.substring(i + 1))) {
        err('malformed Markers entry "$p"');
        continue;
      }
      final route = p.substring(0, i);
      if (!board.startMarkerRoutes.contains(route)) {
        err('Markers: $route is not a starting-marker route of $boardId');
      }
      if (!p.endsWith('g')) err('Markers: starting markers are gold ("$p")');
      if (!seen.add(route)) err('Markers: duplicate route $route');
    }
    if (seen.length != board.startMarkerRoutes.length) {
      err('Markers: expected ${board.startMarkerRoutes.length} entries, found ${seen.length}');
    }
  }
  if (r.header('Missions') != null && !modSet.contains('MC')) {
    err('[Missions] requires module MC');
  }
  if (modSet.contains('MC') && r.header('Missions') == null) {
    warn('module MC is on but there is no [Missions] header');
  }
  if (r.header('Favours') != null) {
    if (!modSet.contains('EF')) err('[Favours] requires module EF');
    final tiles = r.header('Favours')!.split(' ');
    if (tiles.length != players)
      err('[Favours] must list $players tiles (one per player)');
    for (final t in tiles) {
      if (!favourTiles.contains(t)) err('unknown favour tile "$t"');
    }
  } else if (modSet.contains('EF')) {
    warn('module EF is on but there is no [Favours] header');
  }
  if (modSet.contains('MC') &&
      !const {'HT-BASE-3', 'HT-BASE-45'}.contains(boardId)) {
    warn('module MC is only defined for the base boards');
  }

  // ---- movetext -----------------------------------------------------------
  final routes = board.routes;

  bool checkRoute(String route, int line, int col, String what) {
    if (!routes.containsKey(route)) {
      err('$what: unknown route "$route" on $boardId', line, col);
      return false;
    }
    return true;
  }

  bool checkSpace(String space, int line, int col, {String? piece}) {
    final s = splitSpace(space);
    final route = routes[s.route];
    if (route == null) {
      err('unknown route "${s.route}" on $boardId', line, col);
      return false;
    }
    if (s.n < 1 || s.n > route.spaces) {
      err('space $space: route ${route.id} has only ${route.spaces} spaces',
          line, col);
      return false;
    }
    if (piece == 't' && route.merchantOnly.contains(s.n)) {
      err('space $space only accepts a merchant', line, col);
    }
    return true;
  }

  bool checkCity(String city, int line, int col) {
    if (!board.cities.containsKey(city)) {
      err('unknown city "$city" on $boardId', line, col);
      return false;
    }
    return true;
  }

  void checkOffice(String addr, int line, int col) {
    final city = addr.substring(0, 3);
    if (!checkCity(city, line, col)) return;
    final slot = addr.substring(4);
    if (slot.startsWith('a')) {
      if (board.cities[city]!.offices.isEmpty && !board.cities[city]!.green) {
        err('$addr: additional office in a city without offices', line, col);
      }
      return;
    }
    if (!board.hasOffice(city, int.parse(slot))) {
      err(
          '$addr: ${board.cities[city]!.name} has '
          '${board.cities[city]!.offices.length} offices',
          line,
          col);
    }
  }

  void checkMoveArg(String a, int line, int col) {
    final spaces = RegExp(spacePat).allMatches(a).map((m) => m.group(0)!);
    for (final s in spaces) {
      checkSpace(s, line, col);
    }
  }

  var expectedTurn = 1;
  final favourHolder = <String, int>{}; // tile -> seat that bought it
  for (final t in r.turns) {
    if (t.number != expectedTurn) {
      err('turn number ${t.number} out of sequence (expected $expectedTurn)',
          t.line, t.col);
    }
    expectedTurn = t.number + 1;
    if (t.seat < 1 || t.seat > players) {
      err('seat ${t.seat} out of range for $players players', t.line, t.col);
    } else if (startSeat >= 1 && startSeat <= players) {
      final exp = (startSeat - 1 + (t.number - 1)) % players + 1;
      if (t.seat != exp) {
        err(
            'turn ${t.number} is seat ${t.seat}, expected seat $exp '
            '(seats rotate from StartSeat)',
            t.line,
            t.col);
      }
    }
    var draws = 0, placed = 0;
    Item? prev;
    // Seats holding IT that still owe an Income favour response this turn.
    var awaiting = <int>{};
    void flushAwaiting(int l, int c) {
      for (final h in awaiting) {
        warn(
            'seat $h holds the Income favour tile but no response '
            '(ITt, ITm or IT-) follows the income',
            l,
            c);
      }
      awaiting = {};
    }

    for (final it in t.items) {
      final l = it.line, c = it.col;
      if (it is! Comment && !(it is Response && it.isIncomeFavour)) {
        flushAwaiting(l, c);
      }
      switch (it) {
        case Comment():
          continue;
        case Income():
          if (it.traders + it.merchants < 0) err('negative income', l, c);
          if (it.traders + it.merchants > 0 && modSet.contains('EF')) {
            final h = favourHolder['IT'];
            if (h != null && h != t.seat) awaiting = {h};
          }
        case Place():
          checkSpace(it.space, l, c, piece: it.piece);
        case Displace():
          checkSpace(it.space, l, c, piece: it.piece);
        case Move():
          for (final s in it.steps) {
            checkSpace(s.from, l, c);
            checkSpace(s.to, l, c);
          }
        case Favour():
          if (!modSet.contains('EF'))
            err('favour tiles require module EF', l, c);
          if (it.markers.length == 2 &&
              it.markers[0].compareTo(it.markers[1]) > 0) {
            warn('favour markers should be sorted (canonical form)', l, c);
          }
          // Each tile exists once: a second purchase is an error and the
          // original holder stays.
          final held = favourHolder[it.tile];
          if (held != null) {
            err('favour tile ${it.tile} is already held by seat $held', l, c);
          } else {
            favourHolder[it.tile] = t.seat;
          }
        case Bonus():
          final kind = it.marker.substring(0, 2);
          for (final a in it.args) {
            if (kind == 'EX') {
              if (officeRe.hasMatch(a)) checkOffice(a, l, c);
            } else if (kind == 'M3') {
              checkMoveArg(a, l, c);
            }
          }
          if (kind == 'EX' &&
              it.args.length == 2 &&
              it.args[0].substring(0, 3) != it.args[1].substring(0, 3)) {
            err('Exchange offices must be in the same city', l, c);
          }
        case MarkerPlace():
          if (checkRoute(it.route, l, c, 'marker placement')) placed++;
        case Response():
          if (it.seat < 1 || it.seat > players) {
            err('response seat ${it.seat} out of range', l, c);
          }
          if (it.seat == t.seat)
            err('a seat cannot respond to its own displacement', l, c);
          if (it.isIncomeFavour) {
            if (!modSet.contains('EF')) {
              err('the Income favour response requires module EF', l, c);
            } else if (favourHolder['IT'] != it.seat) {
              err('seat ${it.seat} does not hold the Income favour tile (IT)',
                  l, c);
            }
            if (prev is! Income && !(prev is Response && prev.isIncomeFavour)) {
              err('an Income favour response must follow an income (I)', l, c);
            } else if (!awaiting.remove(it.seat) &&
                favourHolder['IT'] == it.seat &&
                it.seat != t.seat) {
              err('no Income favour response is due from seat ${it.seat} here',
                  l, c);
            }
            // Several holders answer in turn order after the active seat.
            int rank(int s) => (s - t.seat + players) % players;
            for (final w in awaiting) {
              if (rank(w) < rank(it.seat)) {
                err('Income favour responses go in turn order (seat $w first)',
                    l, c);
              }
            }
          } else if (prev is! Displace && prev is! Response ||
              (prev is Response && prev.isIncomeFavour)) {
            err('a response must follow a displacement (D)', l, c);
          }
          for (final s in it.steps) {
            if (s.space != null) checkSpace(s.space!, l, c, piece: s.piece);
            if (s.from != null) checkSpace(s.from!, l, c);
          }
        case RouteAction():
          final route = routes[it.route];
          if (!checkRoute(it.route, l, c, 'route action') || route == null)
            break;
          final rw = it.reward;
          if (rw != null) {
            switch (rw.kind) {
              case RewardKind.office:
              case RewardKind.extraOffice:
                if (!checkCity(rw.city!, l, c)) break;
                if (rw.city != route.a && rw.city != route.b) {
                  err('reward city ${rw.city} is not an end of ${route.id}', l,
                      c);
                }
                if (rw.kind == RewardKind.office &&
                    board.cities[rw.city]!.offices.isEmpty) {
                  err('${rw.city} has no offices', l, c);
                }
              case RewardKind.upgrade:
                if (!checkCity(rw.city!, l, c)) break;
                if (rw.city != route.a && rw.city != route.b) {
                  err('upgrade city ${rw.city} is not an end of ${route.id}', l,
                      c);
                }
                if (!board.upgradeList
                    .any((u) => u.$1 == rw.ability && u.$2 == rw.city)) {
                  err('${board.id} has no ${rw.ability} upgrade tile in ${rw.city}',
                      l, c);
                }
              case RewardKind.prestige:
                if (route.a != board.prestigeCity &&
                    route.b != board.prestigeCity) {
                  err('${route.id} does not touch the prestige city ${board.prestigeCity}',
                      l, c);
                }
                if (!board.prestigeLevels.contains(rw.level)) {
                  err('prestige level ${rw.level} does not exist on ${board.id}',
                      l, c);
                }
            }
          }
          if (it.draw != null) {
            draws++;
            if (!markerKinds.contains(it.draw))
              err('unknown marker kind "${it.draw}"', l, c);
          }
          final perm = it.permanent;
          if (perm != null) {
            if (route.permanentMarker != perm.code) {
              err(
                  route.permanentMarker == null
                      ? '${route.id} has no permanent marker'
                      : '${route.id} carries +${route.permanentMarker}, not +${perm.code}',
                  l,
                  c);
            }
            for (final a in perm.args) {
              if (perm.code == 'GC') {
                final city = a.split(':').first;
                if (checkCity(city, l, c) && !board.cities[city]!.green) {
                  err('$city is not a green city', l, c);
                }
              } else {
                checkMoveArg(a, l, c);
              }
            }
          }
      }
      prev = it;
    }
    flushAwaiting(t.line, t.col);
    if (placed > draws) {
      err('turn ${t.number}: $placed marker placement(s) but only $draws draw(s)',
          t.line, t.col);
    }
  }
  return out;
}

/// Checks a decoded HTN-POS [Position] against its board: the board and
/// version exist, every route, space, city and office id exists on it,
/// merchant-only spaces hold merchants, seats fit the player count.
List<Diagnostic> validatePosition(Position p, BoardRegistry registry) {
  final out = <Diagnostic>[];
  void err(String m) => out.add(Diagnostic(Severity.error, m, 0, 0));
  final board = registry[p.board];
  if (board == null) {
    err('unknown board "${p.board}"');
    return out;
  }
  if (p.boardVersion != board.version) {
    err('board version ${p.boardVersion} does not match loaded ${board.version}');
  }
  final n = p.players.length;
  if (!board.playerCounts.contains(n)) {
    err('${board.id} does not support $n players');
  }
  void seat(int s, String what) {
    if (s < 1 || s > n) err('$what: seat $s out of range for $n players');
  }

  if (p.seat != 0) seat(p.seat, 'active seat');
  for (final e in p.spaces.entries) {
    final sp = splitSpace(e.key);
    final r = board.routes[sp.route];
    if (r == null) {
      err('space ${e.key}: unknown route ${sp.route} on ${board.id}');
      continue;
    }
    if (sp.n < 1 || sp.n > r.spaces) {
      err('space ${e.key}: ${r.id} has only ${r.spaces} spaces');
    }
    if (e.value.piece == 't' && r.merchantOnly.contains(sp.n)) {
      err('space ${e.key} only accepts a merchant');
    }
    seat(e.value.seat, 'space ${e.key}');
  }
  for (final e in p.offices.entries) {
    final city = e.key.substring(0, 3);
    final c = board.cities[city];
    if (c == null) {
      err('office ${e.key}: unknown city $city on ${board.id}');
      continue;
    }
    final slot = e.key.substring(4);
    if (!slot.startsWith('a') && int.parse(slot) > c.offices.length) {
      err('office ${e.key}: ${c.name} has only ${c.offices.length} offices');
    }
    seat(e.value.seat, 'office ${e.key}');
  }
  for (final r in p.boardMarkers.keys) {
    if (!board.routes.containsKey(r)) err('board marker: unknown route $r');
  }
  for (final l in p.prestige.keys) {
    if (!board.prestigeLevels.contains(l))
      err('prestige level $l does not exist');
  }
  for (final s in [...p.prestige.values, ...p.eastWest.values]) {
    if (s != 0) seat(s, 'award');
  }
  for (final m
      in RegExp('([A-Z]{3}-[A-Z]{3})(?:\\.([0-9]+))?').allMatches(p.pending)) {
    final r = board.routes[m.group(1)];
    if (r == null) {
      err('pending: unknown route ${m.group(1)}');
    } else if (m.group(2) != null && int.parse(m.group(2)!) > r.spaces) {
      err('pending: space ${m.group(0)} out of range');
    }
  }
  return out;
}
