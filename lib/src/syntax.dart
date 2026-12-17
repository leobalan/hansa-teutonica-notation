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

/// First draft with dedicated canonical positions for the optional headers.
const identifiedRecordSpec = '0.2.0-draft';
final gameIdRe = RegExp(r'^[a-z0-9][a-z0-9._-]*:[A-Za-z0-9][A-Za-z0-9._~-]*$');
final recordChecksumRe = RegExp(r'^sha256:[0-9a-f]{64}$');

bool usesIdentityHeaderOrder(String? spec) {
  final match = RegExp(r'^0\.([0-9]+)(?:\.|-|$)').firstMatch(spec ?? '');
  return (int.tryParse(match?[1] ?? '') ?? 0) >= 2;
}

/// Ordinary (gold/silver) marker kinds.
const markerKinds = {'EX', 'M3', 'AP', 'DV', 'A3', 'A4'};

/// Permanent maritime marker codes.
const permanentCodes = {'M2', 'DP', 'P2', 'GC', 'PW'};

/// Emperor's Favour tile codes.
const favourTiles = {'DA', 'XA', 'IT', 'DC', 'CS', 'AS'};

/// Ability letters.
const abilities = {'A', 'P', 'B', 'K', 'L'};

const htnSpecVersion = '0.1.0-draft';
const supportedRecordSpecs = {htnSpecVersion, identifiedRecordSpec};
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
    (marker[2] == 'g' || marker[2] == 's');
