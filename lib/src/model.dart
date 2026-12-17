/// AST for an HTN game record.
library;

import 'pos.dart';
import 'syntax.dart';

/// A header tag pair, e.g. `[Board "HT-BASE-3"]`.
class Header {
  final String tag;
  final String value;
  const Header(this.tag, this.value);
  @override
  bool operator ==(Object other) =>
      other is Header && other.tag == tag && other.value == value;
  @override
  int get hashCode => Object.hash(tag, value);
  @override
  String toString() => '[$tag "$value"]';
}

/// A whole game record: headers plus turns.
class GameRecord {
  final List<Header> headers;
  final List<Turn> turns;

  /// Comments that appear before the first turn.
  final List<String> leadingComments;
  GameRecord(this.headers, this.turns, {this.leadingComments = const []});

  String? header(String tag) {
    for (final h in headers) {
      if (h.tag == tag) return h.value;
    }
    return null;
  }

  int get players => int.tryParse(header('Players') ?? '') ?? 0;

  /// Compatibility diagnostic for a readable but different 0.x version.
  String? get specVersionWarning {
    final spec = header('Spec');
    if (spec == null ||
        spec == htnSpecVersion ||
        htnSpecVersionRe.firstMatch(spec)?[1] != '0') return null;
    return 'Spec "$spec" differs from supported $htnSpecVersion';
  }

  /// The position the record starts from (the `Position` header), or `null`
  /// when it starts from the standard setup. Throws [PosException] when the
  /// header is not a well-formed HTN-POS string.
  Position? get startPosition {
    final v = header('Position');
    return v == null ? null : Position.decode(v);
  }
}

/// One player turn (`12. 3: ...`).
class Turn {
  final int number;
  final int seat;
  final List<Item> items;
  final int line;
  final int col;
  Turn(this.number, this.seat, this.items, {this.line = 0, this.col = 0});
}

/// Base class of everything that can appear inside a turn.
sealed class Item {
  /// Move annotation (`!`, `?`, `!!`, `??`, `!?`, `?!`) or null.
  String? note;
  int line = 0;
  int col = 0;
}

/// `{comment}` or `; comment`.
class Comment extends Item {
  final String text;
  Comment(this.text);
}

/// `I`, `I3t`, `I2t1m`.
class Income extends Item {
  final int traders;
  final int merchants;
  Income(this.traders, this.merchants);
}

/// `Pt LUB-HAM.2` or `Pt HAM-LUB.1 [BP=m]`.
class Place extends Item {
  final String piece;
  final String space;

  /// Additional pieces paid for Block Trade Route, never for Move or Displace.
  final String? pay;
  Place(this.piece, this.space, {this.pay});
}

/// `Dt LUB-HAM.2 -t`.
class Displace extends Item {
  final String piece;
  final String space;

  /// Pieces paid from the personal supply, e.g. `t`, `tm`.
  final String pay;
  Displace(this.piece, this.space, this.pay);
}

/// One step of a move: `A>B` (move) or `A<>B` (swap).
class Step {
  final String from;
  final String to;
  final bool swap;
  const Step(this.from, this.to, this.swap);
  @override
  String toString() => '$from${swap ? '<>' : '>'}$to';
  @override
  bool operator ==(Object other) =>
      other is Step &&
      other.from == from &&
      other.to == to &&
      other.swap == swap;
  @override
  int get hashCode => Object.hash(from, to, swap);
}

/// `M A>B C<>D`.
class Move extends Item {
  final List<Step> steps;
  Move(this.steps);
}

/// Route reward kinds.
enum RewardKind { office, extraOffice, upgrade, prestige }

/// The reward chosen when creating a route.
class Reward {
  final RewardKind kind;

  /// City code (office, extraOffice, upgrade).
  final String? city;

  /// Piece letter (extraOffice).
  final String? piece;

  /// Marker colour letter (extraOffice).
  final String? colour;

  /// Ability letter (upgrade).
  final String? ability;

  /// Prestige-city VP level (prestige).
  final int? level;
  const Reward.office(String this.city)
      : kind = RewardKind.office,
        piece = null,
        colour = null,
        ability = null,
        level = null;
  const Reward.extraOffice(
      String this.city, String this.piece, String this.colour)
      : kind = RewardKind.extraOffice,
        ability = null,
        level = null;
  const Reward.upgrade(String this.ability, String this.city)
      : kind = RewardKind.upgrade,
        piece = null,
        colour = null,
        level = null;
  const Reward.prestige(int this.level)
      : kind = RewardKind.prestige,
        city = null,
        piece = null,
        colour = null,
        ability = null;

  @override
  String toString() => switch (kind) {
        RewardKind.office => '>$city',
        RewardKind.extraOffice => '>>$city:$piece:$colour',
        RewardKind.upgrade => '^$ability@$city',
        RewardKind.prestige => '\$$level',
      };
}

/// A use of a permanent (maritime) marker offered by a route: `+M2[...]`.
class Permanent {
  final String code;
  final List<String> args;
  const Permanent(this.code, this.args);
}

/// `C STE-MAG >MAG =EX +M2[A>B]`.
class RouteAction extends Item {
  final String route;
  final Reward? reward;

  /// Kind code of the silver marker drawn as a replacement (`=EX`), or null.
  final String? draw;
  Permanent? permanent;
  RouteAction(this.route, this.reward, this.draw, this.permanent);
}

/// `B A3s`, `B DVs[K]`, `B EXs[HAM#1,HAM#2]`, `B M3s[-A,+B<A]`.
class Bonus extends Item {
  /// Kind + colour, e.g. `EXs`.
  final String marker;
  final List<String> args;
  Bonus(this.marker, this.args);
}

/// `F DA[EXs,A3s]`: forfeit the turn to acquire an Emperor's Favour tile.
class Favour extends Item {
  final String tile;
  final List<String> markers;
  Favour(this.tile, this.markers);
}

/// One response step. Tribute ('T') carries the actual mix in [piece], or
/// null for no transfer.
class RespStep {
  /// `R` (displaced piece), `A` (additional piece), `-` (decline the rest) or
  /// `I` (Income favour: the holder of tile `IT` takes a trader or merchant,
  /// [piece] `t`/`m`, or declines, [piece] null).
  final String kind;
  final String? piece;
  final String? space;

  /// Board space an additional piece was lifted from, if any.
  final String? from;
  const RespStep(this.kind, this.piece, this.space, this.from);
}

/// `(2: Rt A-B.1 At A-B.2)`, or `(2: ITt)` after an Income.
class Response extends Item {
  final int seat;
  final List<RespStep> steps;
  Response(this.seat, this.steps);

  /// True for the Income favour response `(s: ITt)`, `(s: ITm)`, `(s: IT-)`.
  bool get isIncomeFavour => steps.isNotEmpty && steps.first.kind == 'I';

  bool get isTribute => steps.isNotEmpty && steps.first.kind == 'T';
}

/// `*GOS-HIL`: place a drawn bonus marker at the end of a turn.
class MarkerPlace extends Item {
  final String route;
  MarkerPlace(this.route);
}
