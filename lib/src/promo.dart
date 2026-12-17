import 'board.dart';
import 'model.dart';
import 'pos.dart';
import 'syntax.dart';

bool _promo(String marker) =>
    marker.length >= 2 && promoKinds.contains(marker.substring(0, 2));

/// A deployed marker is neither a second collectible nor a used desk marker.
Iterable<String> _inventory(Position p) sync* {
  yield* p.boardMarkers.values;
  for (final hand in p.held.values) {
    for (final m in hand) {
      yield m.marker;
    }
  }
  for (final e in p.effects) {
    yield '${e.kind}s';
  }
  for (final q in p.queue) {
    yield '${q.split(':').last}s';
  }
}

bool _hasPromos(Position p) =>
    p.effects.isNotEmpty ||
    p.pile.keys.any(_promo) ||
    _inventory(p).any(_promo);

void checkPromoPosition(Position p, Board board, void Function(String) error) {
  if (!_hasPromos(p)) return;
  for (final e in p.effects) {
    if (!board.routes.containsKey(e.route))
      error('unknown promo route ${e.route}');
    if (e.kind != 'BL' && e.kind != 'TR') error('invalid effect ${e.kind}');
    if (e.owner < 1 || e.owner > p.players.length)
      error('invalid effect owner ${e.owner}');
  }
  for (final seat in p.held.keys) {
    if (seat < 1 || seat > p.players.length)
      error('invalid marker holder $seat');
  }
  final silver = {...p.pile};
  final gold = <String>[];
  var unknown = 0;
  for (final m in _inventory(p)) {
    if (m == '??s') {
      unknown++;
    } else if (!isMarker(m)) {
      error('invalid marker $m');
    } else if (m.endsWith('g')) {
      gold.add(m);
    } else {
      silver.update(m.substring(0, 2), (n) => n + 1, ifAbsent: () => 1);
    }
  }
  if ((gold..sort()).join(' ') != 'APg EXg M3g') {
    error('a promo position must account for the three gold starters');
  }
  for (final e in silver.entries) {
    if (!markerKinds.contains(e.key) ||
        e.value < 0 ||
        e.value > (standardSilverPool[e.key] ?? 2)) {
      error('invalid silver count for ${e.key}');
    }
  }
  if (silver.values.fold(unknown, (a, b) => a + b) != 12) {
    error('a promo position must account for exactly 12 silver markers');
  }
}

/// Tracks only marker locations and explicit choices, not gameplay legality.
/// Legacy excerpts without a declared pool need not start with full inventories.
class PromoChecks {
  final Board board;
  final void Function(String, int, int) error;
  final _pool = <String, int>{};
  final _collectibles = <String, String>{};
  final _hands = <int, List<String>>{};
  final _spent = <int, List<String>>{};
  final _queue = <String>[];
  final _effects = <RouteEffect>[];
  final _due = <int>[];
  bool _tracked = false;

  PromoChecks(GameRecord record, this.board, Position? start, this.error) {
    if (start != null) {
      if (!_hasPromos(start)) return;
      _tracked = true;
      _pool.addAll(start.pile);
      _collectibles.addAll(start.boardMarkers);
      _effects.addAll(start.effects);
      for (final e in start.held.entries) {
        for (final m in e.value) {
          ((m.used ? _spent : _hands)[e.key] ??= []).add(m.marker);
        }
      }
      for (final q in start.queue) {
        final kind = q.split(':').last;
        _queue.add(kind == '??' ? kind : '${kind}s');
      }
      return;
    }
    final pool = record.header('SilverPool');
    if (pool == null) return;
    try {
      _pool.addAll(parseSilverCounts(pool));
    } on FormatException catch (e) {
      error('[SilverPool] ${e.message}', 0, 0);
      return;
    }
    if (_pool.values.fold(0, (a, b) => a + b) != 12) {
      error('[SilverPool] expected exactly 12 silver markers', 0, 0);
      return;
    }
    _tracked = true;
    for (final entry in (record.header('Markers') ?? '').split(' ')) {
      final parts = entry.split('=');
      if (parts.length == 2) _collectibles[parts.first] = parts.last;
    }
  }

  void finishTributes(int line, int col) {
    if (_due.isNotEmpty) {
      error('missing Tribute response for seat ${_due.first}', line, col);
      _due.clear();
    }
  }

  void _office(String city) {
    for (final effect in _effects) {
      if (effect.kind == 'TR' && effect.route.split('-').contains(city)) {
        _due.add(effect.owner);
      }
    }
  }

  void check(int seat, Item item) {
    void err(String message) => error(message, item.line, item.col);
    if (item is Response && item.isTribute) {
      if (!_due.remove(item.seat)) err('no Tribute due to seat ${item.seat}');
      return;
    }
    finishTributes(item.line, item.col);
    if (item is Place) {
      final route = splitSpace(item.space).route;
      final blocks =
          _effects.where((e) => e.kind == 'BL' && e.route == route).length;
      if ((item.pay?.length ?? 0) != blocks) {
        err('Block payment on $route: expected $blocks extra piece(s)');
      }
      return;
    }
    if (!_tracked) {
      if ((item is RouteAction && promoKinds.contains(item.draw)) ||
          (item is Bonus && _promo(item.marker)) ||
          (item is Favour && item.markers.any(_promo))) {
        err('promo markers require [SilverPool] or a promo [Position]');
      }
      return;
    }

    final hand = _hands[seat] ??= [];
    final spent = _spent[seat] ??= [];
    bool take(String marker) {
      if (hand.remove(marker)) return true;
      err('seat $seat does not hold an unused $marker');
      return false;
    }

    if (item is RouteAction) {
      final collected = _collectibles.remove(item.route);
      if (collected != null) {
        hand.add(collected);
        if (item.draw == null && _pool.isNotEmpty) err('missing silver draw');
      }
      final draw = item.draw;
      if (draw != null) {
        if (collected == null) err('no collectible marker on ${item.route}');
        final left = _pool[draw] ?? 0;
        if (left == 0) {
          err('no $draw left in the silver pool');
        } else {
          if (left == 1) {
            _pool.remove(draw);
          } else {
            _pool[draw] = left - 1;
          }
          _queue.add('${draw}s');
        }
      }
      final reward = item.reward;
      if (reward != null &&
          (reward.kind == RewardKind.office ||
              reward.kind == RewardKind.extraOffice)) {
        if (reward.kind == RewardKind.extraOffice) {
          final ap = 'AP${reward.colour}';
          if (take(ap)) spent.add(ap);
        }
        _office(reward.city!);
      }
      final perm = item.permanent;
      if (perm != null && perm.code == 'GC' && perm.args.isNotEmpty) {
        _office(perm.args.first.split(':').first);
      }
    } else if (item is MarkerPlace && _queue.isNotEmpty) {
      if (_collectibles.containsKey(item.route)) {
        err('a collectible already occupies ${item.route}');
      }
      final next = _queue.removeAt(0);
      if (next == '??') {
        err('cannot replay an unknown queued marker');
      } else {
        _collectibles[item.route] = next;
      }
    } else if (item is Favour) {
      for (final m in item.markers) {
        if (take(m)) spent.add(m);
      }
    } else if (item is Bonus) {
      if (!take(item.marker)) return;
      final kind = item.marker.substring(0, 2);
      if (kind == 'XB') {
        final target = int.parse(item.args.first);
        final chosen = item.args.last;
        if (target == seat || _spent[target]?.remove(chosen) != true) {
          err('Exchange needs a used marker of another player');
          return;
        }
        _spent[target]!.add(item.marker);
        hand.add(chosen);
      } else if (kind == 'TR' || kind == 'BL') {
        final route = item.args.single;
        if (!board.routes.containsKey(route)) err('unknown promo route $route');
        _effects.add((route: route, kind: kind, owner: seat));
      } else {
        spent.add(item.marker);
      }
    }
  }
}
