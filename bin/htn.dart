import 'dart:convert';
import 'dart:io';

import 'package:htn/htn.dart';

const usage = '''
htn - Hansa Teutonica Notation tools

Usage:
  htn parse    <file|->            Parse a record; print a summary or the first error.
  htn format   <file|-> [--keep-comments] [--write]
                                   Print (or with --write, rewrite) the canonical form.
  htn validate <file|-> [--boards DIR]
                                   Parse, then check the record against its board.
  htn stamp    <file|-> --game-id SOURCE:ID
                                   Write an identified, checksummed 0.2 export to stdout.
  htn stats    <file|-> [--boards DIR]
                                   Print counts of turns and actions.
  htn pos      <position-string>   Decode a HTN-POS string and re-encode it.

Exit status: 0 ok, 1 invalid input, 64 usage error.''';

String read(String path) {
  if (path != '-') return File(path).readAsStringSync();
  final b = StringBuffer();
  String? line;
  while ((line = stdin.readLineSync(encoding: utf8)) != null) {
    b.writeln(line);
  }
  return b.toString();
}

String boardsDir(List<String> args) {
  final i = args.indexOf('--boards');
  if (i >= 0 && i + 1 < args.length) return args[i + 1];
  // Default: ../boards next to this script, else ./boards.
  final script = File.fromUri(Platform.script).parent.parent.path;
  for (final c in ['$script/boards', 'boards']) {
    if (Directory(c).existsSync()) return c;
  }
  return 'boards';
}

int main(List<String> argv) {
  if (argv.isEmpty || argv.first == '-h' || argv.first == '--help') {
    stdout.writeln(usage);
    return argv.isEmpty ? 64 : 0;
  }
  final cmd = argv.first;
  final rest = argv.skip(1).toList();
  final positional = <String>[];
  String? gameId;
  for (var i = 0; i < rest.length; i++) {
    if (rest[i] == '--boards') {
      i++;
    } else if (cmd == 'stamp' && rest[i] == '--game-id') {
      if (gameId != null || i + 1 >= rest.length) {
        stderr.writeln('stamp expects exactly one --game-id SOURCE:ID');
        return 64;
      }
      gameId = rest[++i];
    } else if (!rest[i].startsWith('--') || rest[i] == '-') {
      positional.add(rest[i]);
    }
  }
  if (positional.isEmpty) {
    stderr.writeln('missing input\n$usage');
    return 64;
  }
  final file = positional.first;
  try {
    switch (cmd) {
      case 'parse':
        final r = parseRecord(read(file));
        warnAboutSpec(r);
        stdout.writeln(
            'ok: ${r.headers.length} headers, ${r.turns.length} turns');
        return 0;
      case 'format':
        final text = read(file);
        final r = parseRecord(text);
        warnAboutSpec(r);
        final out =
            writeRecord(r, keepCommentary: rest.contains('--keep-comments'));
        if (rest.contains('--write') && file != '-') {
          File(file).writeAsStringSync(out);
        } else {
          stdout.add(utf8.encode(out));
        }
        return 0;
      case 'validate':
        final r = parseRecord(read(file));
        final diags = validateRecord(r, BoardRegistry.load(boardsDir(rest)));
        for (final d in diags) {
          stdout.writeln('$file:$d');
        }
        final errors = diags.where((d) => d.severity == Severity.error).length;
        stdout.writeln(errors == 0
            ? 'valid (${diags.length - errors} warnings)'
            : 'invalid: $errors errors');
        return errors == 0 ? 0 : 1;
      case 'stamp':
        if (gameId == null || positional.length != 1) {
          stderr.writeln('usage: htn stamp <file|-> --game-id SOURCE:ID');
          return 64;
        }
        final r = stampRecord(parseRecord(read(file)), gameId: gameId);
        stdout.add(utf8.encode(
            writeRecord(r, keepCommentary: rest.contains('--keep-comments'))));
        return 0;
      case 'stats':
        final r = parseRecord(read(file));
        warnAboutSpec(r);
        stdout.write(stats(r));
        return 0;
      case 'pos':
        final p = Position.decode(file);
        stdout.writeln(p.encode());
        return 0;
      default:
        stderr.writeln('unknown command "$cmd"\n$usage');
        return 64;
    }
  } on HtnParseException catch (e) {
    stderr.writeln('$file:${e.line}:${e.column}: error: ${e.message}');
    return 1;
  } on PosException catch (e) {
    stderr.writeln('error: ${e.message}');
    return 1;
  } on FormatException catch (e) {
    stderr.writeln('error: ${e.message}');
    return 1;
  } on FileSystemException catch (e) {
    stderr.writeln('error: ${e.message} (${e.path})');
    return 1;
  }
}

void warnAboutSpec(GameRecord r) {
  final warning = r.specVersionWarning;
  if (warning != null) stderr.writeln('warning: $warning');
}

String stats(GameRecord r) {
  final counts = <String, int>{};
  void inc(String k) => counts[k] = (counts[k] ?? 0) + 1;
  var items = 0;
  for (final t in r.turns) {
    for (final it in t.items) {
      if (it is Comment) continue;
      items++;
      inc(switch (it) {
        Income() => 'income',
        Place() => 'place',
        Displace() => 'displace',
        Move() => 'move',
        RouteAction() => 'route',
        Bonus() => 'bonus marker',
        Favour() => 'favour',
        Response() => 'response',
        MarkerPlace() => 'marker placement',
        Comment() => '',
      });
    }
  }
  final b = StringBuffer()
    ..writeln('board: ${r.header('Board')} v${r.header('BoardVersion') ?? '?'}')
    ..writeln('players: ${r.header('Players')}')
    ..writeln('turns: ${r.turns.length}')
    ..writeln('items: $items');
  for (final e in (counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value)))) {
    b.writeln('  ${e.key}: ${e.value}');
  }
  return b.toString();
}
