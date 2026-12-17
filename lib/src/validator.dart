import 'board.dart';
import 'model.dart';
import 'pos.dart';
import 'syntax.dart';
import 'writer.dart';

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
  } else if (htnSpecVersionRe.firstMatch(spec)?[1] != '0') {
    err('unsupported Spec "$spec" (this validator implements 0.x)');
  } else if (r.specVersionWarning case final warning?) {
    warn(warning);
  }
  final gameId = r.header('GameId');
  if (gameId != null && !gameIdRe.hasMatch(gameId)) {
    err('[GameId] must have the form source:id');
  }
  final checksum = r.header('Checksum');
  if (checksum != null) {
    if (!recordChecksumRe.hasMatch(checksum)) {
      err('[Checksum] must be sha256: followed by 64 lowercase hex digits');
    } else if (checksum != recordChecksum(r)) {
      err('[Checksum] does not match the canonical record');
    }
  }
  final boardId = r.header('Board');
  if (boardId == null) {
    err('missing [Board] header');
    return out;
  }
  if (registry[boardId] == null) {
    err('unknown board "$boardId"');
    return out;
  }
  final bvText = r.header('BoardVersion');
  if (bvText == null) {
    err('missing [BoardVersion] header');
    return out;
  }
  final bv = int.tryParse(bvText);
  final board = bv == null ? null : registry.resolve(boardId, bv);
  if (board == null) {
    err('unknown BoardVersion "$bvText" for $boardId (installed: '
        '${registry.versionsOf(boardId).join(', ')})');
    return out;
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
  final mods = r.header('Modules');
  if (mods == null) err('missing [Modules] header (use "-" for none)');
  final modSet = <String>{};
  if (mods != null && mods != '-') {
    for (final m in mods.split('+')) {
      if (m != 'MC' && m != 'EF') err('unknown module "$m"');
      modSet.add(m);
    }
  }
  // A [Position] header replaces the standard setup.
  Position? start;
  if (r.header('Position') != null) {
    try {
      start = r.startPosition;
    } on PosException catch (e) {
      err('[Position] $e');
      return out;
    }
  }
  if (start != null) {
    for (final d in validatePosition(start, registry)) {
      err('[Position] ${d.message}');
    }
    if (start.board != boardId) {
      err('[Position] is on ${start.board} but [Board] is $boardId');
    }
    if (bv != null && bv != start.boardVersion) {
      err('[Position] has board version ${start.boardVersion} '
          'but [BoardVersion] is $bv');
    }
    if (start.players.length != players) {
      err('[Position] has ${start.players.length} players '
          'but [Players] is $players');
    }
    final posModules = start.modules.toSet();
    if (posModules.length != modSet.length || !posModules.containsAll(modSet)) {
      err('[Position] modules do not match [Modules]');
    }
    if (start.pending != '-') {
      err('[Position] must be between actions (pending field "-"): movetext '
          'cannot continue a half-finished action');
    }
    if (start.over || start.seat == 0) {
      err('[Position] is a finished game; no record can start from it');
      return out;
    }
    for (final tag in const ['StartSeat', 'Markers', 'Missions', 'Favours']) {
      if (r.header(tag) != null) {
        err('[$tag] must be omitted with [Position]: the position holds it');
      }
    }
  }
  final startSeat =
      start?.seat ?? int.tryParse(r.header('StartSeat') ?? '1') ?? 0;
  final startTurn = start?.turn ?? 1;
  if (startSeat < 1 || startSeat > players) err('StartSeat out of range');
  for (var i = 1; i <= 5; i++) {
    if (r.header('Seat$i') != null && i > players)
      err('Seat$i header but only $players players');
  }

  final markers = r.header('Markers');
  if (start != null) {
    // Marker, mission and favour state come from the position.
  } else if (markers == null) {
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
    // Standard setup: exactly one each of Exchange, Additional Post and
    // Move Three, in any arrangement over the three tavern routes.
    final kinds = [
      for (final p in markers.split(' ').where((s) => s.isNotEmpty))
        if (p.contains('=')) p.substring(p.indexOf('=') + 1)
    ]..sort();
    if (kinds.length == board.startMarkerRoutes.length &&
        kinds.join(' ') != 'APg EXg M3g') {
      err('Markers: standard setup uses exactly one each of EXg, APg and M3g '
          '(found ${kinds.join(' ')})');
    }
  }
  final missions = r.header('Missions');
  if (missions != null && !modSet.contains('MC')) {
    err('[Missions] requires module MC');
  }
  if (missions != null) {
    final seats = <int>{};
    final cards = <String>{};
    for (final token in missions.trim().split(RegExp(r'\s+'))) {
      final match = RegExp(r'^([1-5])=(M[1-9])$').firstMatch(token);
      if (match == null) {
        err('[Missions]: invalid assignment "$token"');
        continue;
      }
      final seat = int.parse(match[1]!);
      if (seat > players) err('[Missions]: seat $seat out of range');
      if (!seats.add(seat)) err('[Missions]: seat $seat is listed twice');
      if (!cards.add(match[2]!))
        err('[Missions]: card ${match[2]} is dealt twice');
    }
    if (seats.length < players) {
      warn(
          '[Missions]: incomplete deal; exact mission scoring needs all cards');
    }
  }
  if (start == null && modSet.contains('MC') && missions == null) {
    warn('module MC is on but there is no [Missions] header');
  }
  Set<String>? availableFavours;
  if (r.header('Favours') != null) {
    if (!modSet.contains('EF')) err('[Favours] requires module EF');
    final tiles = r.header('Favours')!.split(' ');
    availableFavours = tiles.toSet();
    if (availableFavours.length != tiles.length) {
      err('[Favours] cannot list the same tile twice');
    }
    if (tiles.length != players)
      err('[Favours] must list $players tiles (one per player)');
    for (final t in tiles) {
      if (!favourTiles.contains(t)) err('unknown favour tile "$t"');
    }
  } else if (start == null && modSet.contains('EF')) {
    warn('module EF is on but there is no [Favours] header');
  } else if (start != null) {
    availableFavours = start.favourDisplay.toSet();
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

  void checkTransition(String from, String to, int line, int col,
      {required bool sameCountry}) {
    final origin = routes[splitSpace(from).route]?.country;
    final destination = routes[splitSpace(to).route]?.country;
    if (origin == null || destination == null) return;
    if (origin != destination && (sameCountry || destination != 'E')) {
      err('Britannia: illegal country transition from $from to $to', line, col);
    }
  }

  var expectedTurn = startTurn;
  // tile -> seat that holds it; a [Position] start may already hold tiles.
  final favourHolder = <String, int>{
    if (start != null)
      for (final e in start.favourOwned.entries)
        for (final tile in e.value) tile: e.key,
  };
  for (final t in r.turns) {
    if (t.number != expectedTurn) {
      err('turn number ${t.number} out of sequence (expected $expectedTurn)',
          t.line, t.col);
    }
    expectedTurn = t.number + 1;
    if (t.seat < 1 || t.seat > players) {
      err('seat ${t.seat} out of range for $players players', t.line, t.col);
    } else if (startSeat >= 1 && startSeat <= players) {
      final exp = (startSeat - 1 + (t.number - startTurn)) % players + 1;
      if (t.seat != exp) {
        err(
            'turn ${t.number} is seat ${t.seat}, expected seat $exp '
            '(seats rotate from ${start == null ? 'StartSeat' : '[Position]'})',
            t.line,
            t.col);
      }
    }
    // Markers already drawn and waiting in the starting position may be
    // placed at the end of its turn.
    var draws = start != null && t.number == start.turn
            ? start.queue.where((q) => q.startsWith('${t.seat}:')).length
            : 0,
        placed = 0;
    Item? prev;
    Displace? openDisplacement;
    int? respondingSeat;
    var relocations = 0;
    var declinedExtras = false;
    void finishDisplacement() {
      final d = openDisplacement;
      if (d != null && relocations != 1) {
        err('a completed displacement needs exactly one R relocation', d.line,
            d.col);
      }
      openDisplacement = null;
    }

    final replacementRoutes = <String>{};
    var boughtFavour = false;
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
      if (it is! Comment && !(it is Response && !it.isIncomeFavour)) {
        finishDisplacement();
      }
      if (placed > 0 && it is! Comment && it is! MarkerPlace) {
        err('only marker placements may follow the first replacement placement',
            l, c);
      }
      if (boughtFavour && it is! Comment) {
        warn('no gameplay may follow a Favour purchase in the same turn', l, c);
      }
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
          openDisplacement = it;
          respondingSeat = null;
          relocations = 0;
          declinedExtras = false;
        case Move():
          for (final s in it.steps) {
            checkSpace(s.from, l, c);
            checkSpace(s.to, l, c);
            checkTransition(s.from, s.to, l, c, sameCountry: false);
            if (s.swap) {
              checkTransition(s.to, s.from, l, c, sameCountry: false);
            }
          }
        case Favour():
          if (!modSet.contains('EF'))
            err('favour tiles require module EF', l, c);
          if (boughtFavour)
            err('only one Favour may be purchased per turn', l, c);
          if (prev != null ||
              (start != null &&
                  t.number == start.turn &&
                  (start.actionsTaken != 0 || start.bonusActions != 0))) {
            err('a Favour purchase must be at the start of the turn', l, c);
          }
          boughtFavour = true;
          if (it.markers.length == 2 &&
              it.markers[0].compareTo(it.markers[1]) > 0) {
            warn('favour markers should be sorted (canonical form)', l, c);
          }
          // Each tile exists once: a second purchase is an error and the
          // original holder stays.
          final held = favourHolder[it.tile];
          if (held != null) {
            err('favour tile ${it.tile} is already held by seat $held', l, c);
          } else if (availableFavours != null &&
              !availableFavours.remove(it.tile)) {
            err('favour tile ${it.tile} is not in the display', l, c);
          } else {
            favourHolder[it.tile] = t.seat;
          }
        case Bonus():
          final kind = it.marker.substring(0, 2);
          if (kind == 'AP') {
            err('Additional Post is spent as a >> route reward', l, c);
          }
          final heldSources = <String>{};
          var pickups = 0;
          for (final a in it.args) {
            if (kind == 'EX') {
              if (officeRe.hasMatch(a)) checkOffice(a, l, c);
            } else if (kind == 'M3') {
              checkMoveArg(a, l, c);
              if (a.startsWith('-')) {
                if (++pickups > 3)
                  err('Move Three allows at most three pickups', l, c);
                if (!heldSources.add(a.substring(1))) {
                  err('Move Three cannot lift a source already held', l, c);
                }
              } else {
                final ends = a.substring(1).split('<');
                if (!heldSources.remove(ends[1])) {
                  err('Move Three drop must name a currently held source', l,
                      c);
                }
                checkTransition(ends[1], ends[0], l, c, sameCountry: true);
              }
            }
          }
          // Only the last gameplay item of a live prefix may still hold pieces.
          if (heldSources.isNotEmpty &&
              (t != r.turns.last ||
                  it != t.items.lastWhere((x) => x is! Comment))) {
            err('Move Three must place all held pieces before continuing', l,
                c);
          }
          if (kind == 'EX' && it.args.length == 2) {
            final left = it.args[0].split('#');
            final right = it.args[1].split('#');
            if (left[0] != right[0]) {
              err('Exchange offices must be in the same city', l, c);
            } else if (left[1].startsWith('a') || right[1].startsWith('a')) {
              // A given additional address could be green-city or Additional
              // Post. Resolving that origin requires replay.
              if (board.cities[left[0]]?.green == false) {
                err('Exchange cannot use an Additional Trading Post', l, c);
              }
            } else if ((int.parse(left[1]) - int.parse(right[1])).abs() != 1) {
              err('Exchange needs two adjacent offices', l, c);
            }
          }
        case MarkerPlace():
          if (checkRoute(it.route, l, c, 'marker placement')) {
            placed++;
            if (routes[it.route]!.permanentMarker != null) {
              err('marker placement: ${it.route} already has a permanent bonus marker',
                  l, c);
            }
            if (!replacementRoutes.add(it.route)) {
              err('cannot place two replacement markers on ${it.route}', l, c);
            }
            final country = routes[it.route]!.country;
            if (country == 'W' || country == 'S') {
              err(
                  'Britannia: replacement markers cannot be placed on Welsh '
                  'or Scottish routes (${it.route})',
                  l,
                  c);
            }
          }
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
          } else {
            if (openDisplacement == null) {
              err('a response must follow a displacement (D)', l, c);
            } else {
              respondingSeat ??= it.seat;
              if (respondingSeat != it.seat) {
                err('one seat must answer the entire displacement', l, c);
              }
              for (final step in it.steps) {
                if (step.kind == 'R') {
                  if (++relocations > 1) {
                    err('a displacement can only relocate one displaced piece',
                        l, c);
                  }
                } else if (declinedExtras) {
                  err('no extra placements are allowed after A-', l, c);
                } else if (step.kind == '-') {
                  declinedExtras = true;
                }
              }
            }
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
                if (perm.code == 'M2') {
                  final ends = a.split(RegExp(r'<>|>'));
                  checkTransition(ends[0], ends[1], l, c, sameCountry: true);
                } else if (perm.code == 'PW') {
                  final target = a.substring(2).split('<').first;
                  final country = routes[splitSpace(target).route]?.country;
                  if (country != null && country != 'W' && country != 'S') {
                    err('Britannia: +PW must place pieces in Wales or Scotland',
                        l, c);
                  }
                }
              }
            }
          }
      }
      prev = it;
    }
    // The last turn can be a live prefix; a later turn closes this response.
    if (t != r.turns.last) finishDisplacement();
    flushAwaiting(t.line, t.col);
    if (placed > draws) {
      err('turn ${t.number}: $placed marker placement(s) but only $draws draw(s)',
          t.line, t.col);
    }
    if (t != r.turns.last && placed < draws) {
      err(
          'turn ${t.number}: ${draws - placed} replacement marker(s) unplaced '
          'before the next turn',
          t.line,
          t.col);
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
  if (registry[p.board] == null) {
    err('unknown board "${p.board}"');
    return out;
  }
  final board = registry.resolve(p.board, p.boardVersion);
  if (board == null) {
    err('unknown board version ${p.boardVersion} for ${p.board} (installed: '
        '${registry.versionsOf(p.board).join(', ')})');
    return out;
  }
  final n = p.players.length;
  if (!board.playerCounts.contains(n)) {
    err('${board.id} does not support $n players');
  }
  void seat(int s, String what) {
    if (s < 1 || s > n) err('$what: seat $s out of range for $n players');
  }

  if (p.seat != 0) seat(p.seat, 'active seat');
  if (p.over != (p.seat == 0)) {
    err('active seat must be 0 exactly when the game is over');
  }
  final playerSeats = p.players.map((player) => player.seat).toSet();
  if (playerSeats.length != n ||
      !List.generate(n, (i) => i + 1).every(playerSeats.contains)) {
    err('player entries must contain each seat from 1 to $n exactly once');
  }
  for (final player in p.players) {
    const ids = ['A', 'P', 'B', 'K', 'L'];
    if (player.levels.length != ids.length) {
      err('seat ${player.seat}: expected five ability levels');
      continue;
    }
    for (var i = 0; i < ids.length; i++) {
      final track = board.tracks[ids[i]];
      final level = player.levels[i];
      if (level < 1 || (track != null && level > track.length)) {
        err('seat ${player.seat}: invalid ${ids[i]} ability level $level');
      }
    }
  }
  for (final pending in p.queue) {
    final parts = pending.split(':');
    final who = int.tryParse(parts.first);
    if (parts.length != 2 || who == null) {
      err('invalid pending marker $pending');
      continue;
    }
    seat(who, 'marker queue');
    if (parts[1] != '??' && !markerKinds.contains(parts[1])) {
      err('unknown queued marker ${parts[1]}');
    }
  }
  if (p.pending.startsWith('D') && p.pending.length > 1) {
    final responder = int.tryParse(p.pending[1]);
    if (responder != null) seat(responder, 'pending displacement');
  }
  if (p.missions.isNotEmpty && !p.modules.contains('MC')) {
    err('mission cards require module MC');
  }
  final missionCards = <String>{};
  for (final e in p.missions.entries) {
    seat(e.key, 'mission');
    if (!RegExp(r'^M[1-9]$').hasMatch(e.value)) {
      err('unknown mission card ${e.value}');
    }
    if (!missionCards.add(e.value))
      err('mission card ${e.value} is dealt twice');
  }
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
    if (slot.startsWith('a') && e.value.viaGreen && !c.green) {
      err('office ${e.key}: a Green City office needs a green city');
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
