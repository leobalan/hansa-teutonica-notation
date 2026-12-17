/// Lexical patterns shared by the parser, writer and validators.
library;

const cityPat = '[A-Z]{3}';
const routePat = '[A-Z]{3}-[A-Z]{3}';
const spacePat = '$routePat\\.[0-9]+';
const officePat = '[A-Z]{3}#(?:[0-9]+|a[0-9]+)';

final cityRe = RegExp('^$cityPat\$');
final routeRe = RegExp('^$routePat\$');
final spaceRe = RegExp('^$spacePat\$');
final officeRe = RegExp('^$officePat\$');

/// Ordinary (gold/silver) marker kinds.
const markerKinds = {'EX', 'M3', 'AP', 'DV', 'A3', 'A4', ...promoKinds};
const promoKinds = {'XB', 'TR', 'BL'};

/// Counts in a standard twelve-marker silver supply. Gold starters are separate.
const standardSilverPool = {
  'A3': 2,
  'A4': 2,
  'AP': 3,
  'DV': 2,
  'EX': 2,
  'M3': 1
};

/// The two-letter code includes any digit, so M31 means one M3.
Map<String, int> parseSilverCounts(String value) {
  final counts = <String, int>{};
  for (final entry in value.split(',')) {
    final m = RegExp(r'^([A-Z][A-Z0-9])([1-9][0-9]*)$').firstMatch(entry);
    if (m == null || !markerKinds.contains(m[1]) || counts.containsKey(m[1])) {
      throw FormatException('invalid or duplicate silver entry "$entry"');
    }
    final kind = m[1]!;
    final count = int.tryParse(m[2]!);
    if (count == null || count > (standardSilverPool[kind] ?? 2)) {
      throw FormatException('too many silver copies of $kind');
    }
    counts[kind] = count;
  }
  return counts;
}

String writeSilverCounts(Map<String, int> counts) =>
    (counts.keys.where((k) => counts[k]! > 0).toList()..sort())
        .map((k) => '$k${counts[k]}')
        .join(',');

/// Permanent maritime marker codes.
const permanentCodes = {'M2', 'DP', 'P2', 'GC', 'PW'};

/// Emperor's Favour tile codes.
const favourTiles = {'DA', 'XA', 'IT', 'DC', 'CS', 'AS'};

/// Ability letters.
const abilities = {'A', 'P', 'B', 'K', 'L'};

const htnSpecVersion = '0.1.0-draft';
final htnSpecVersionRe =
    RegExp(r'^(0|[1-9][0-9]*)\.[0-9]+(?:\.[0-9]+)?(?:-[a-zA-Z0-9.-]+)?$');

/// Annotation glyphs, longest first.
const annotations = ['!!', '??', '!?', '?!', '!', '?'];

/// Splits `LUB-HAM.3` into route `LUB-HAM` and number 3.
({String route, int n}) splitSpace(String space) {
  final i = space.lastIndexOf('.');
  return (route: space.substring(0, i), n: int.parse(space.substring(i + 1)));
}

/// Is [marker] a valid marker string such as `EXs` or `A3g`?
bool isMarker(String marker) =>
    marker.length == 3 &&
    markerKinds.contains(marker.substring(0, 2)) &&
    (marker[2] == 's' ||
        (marker[2] == 'g' && !promoKinds.contains(marker.substring(0, 2))));
