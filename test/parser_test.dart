import 'package:htn/htn.dart';
import 'package:test/test.dart';

const hdr = '''
[Spec "0.1.0-draft"]
[Board "HT-BASE-3"]
[BoardVersion "1"]
[Players "3"]
[Modules "-"]
[Markers "BRE-OSN=APg GOS-HIL=EXg LUN-PER=M3g"]
''';

GameRecord parse(String movetext) => parseRecord('$hdr\n$movetext\n');

Item only(String items) => parse('1. 1: $items').turns.single.items.single;

void expectError(String text, {int? line, int? col, Pattern? message}) {
  try {
    parseRecord(text);
    fail('expected a parse error for:\n$text');
  } on HtnParseException catch (e) {
    if (line != null) expect(e.line, line, reason: e.toString());
    if (col != null) expect(e.column, col, reason: e.toString());
    if (message != null) expect(e.message, contains(message));
  }
}

void main() {
  group('headers', () {
    test('tag pairs parse in order', () {
      final r = parseRecord(hdr);
      expect(r.header('Board'), 'HT-BASE-3');
      expect(r.players, 3);
      expect(r.headers.length, 6);
    });
    test('unknown tags are kept', () {
      final r = parseRecord('$hdr[Note "hi"]\n');
      expect(r.header('Note'), 'hi');
    });
    test('Spec rejects unsupported major versions and exposes 0.x warnings',
        () {
      for (final version in ['1.0', '0.nope']) {
        expectError(hdr.replaceFirst('0.1.0-draft', version),
            line: 1, message: 'Spec');
      }
      final compatible = parseRecord(hdr.replaceFirst('0.1.0-draft', '0.1.1'));
      expect(compatible.specVersionWarning, contains('0.1.1'));
      expect(writeRecord(compatible), contains('[Spec "0.1.1"]'));
      expect(parseRecord(hdr).specVersionWarning, isNull);
    });
    test('malformed header is an error with position', () {
      expectError('[Spec 0.1]\n', line: 1);
    });
    test('unterminated value', () {
      expectError('[Spec "0.1\n', line: 1);
    });
  });

  group('turns', () {
    test('turn header', () {
      final t = parse('1. 2: Pt GOT-QUE.1').turns.single;
      expect(t.number, 1);
      expect(t.seat, 2);
    });
    test('seat 0 and seat 6 are rejected', () {
      expectError('$hdr\n1. 0: I\n');
      expectError('$hdr\n1. 6: I\n');
    });
    test('several turns, items may continue on following lines', () {
      final r = parse('1. 1: I3t\n  Pt GOT-QUE.1\n2. 2: I3t');
      expect(r.turns.length, 2);
      expect(r.turns[0].items.length, 2);
    });
    test('missing seat is an error', () {
      expectError('$hdr\n1: I\n');
    });
  });

  group('income I', () {
    test('bare', () {
      final i = only('I') as Income;
      expect([i.traders, i.merchants], [0, 0]);
    });
    test('traders', () {
      final i = only('I3t') as Income;
      expect([i.traders, i.merchants], [3, 0]);
    });
    test('traders and merchants', () {
      final i = only('I2t1m') as Income;
      expect([i.traders, i.merchants], [2, 1]);
    });
    test('merchants only', () {
      final i = only('I1m') as Income;
      expect([i.traders, i.merchants], [0, 1]);
    });
    test('bad unit', () => expectError('$hdr\n1. 1: I3x\n'));
  });

  group('place P', () {
    test('trader', () {
      final p = only('Pt HAM-LUB.2') as Place;
      expect([p.piece, p.space], ['t', 'HAM-LUB.2']);
    });
    test('merchant', () => expect((only('Pm HAM-LUB.1') as Place).piece, 'm'));
    test('missing space', () => expectError('$hdr\n1. 1: Pt\n'));
    test('malformed space', () => expectError('$hdr\n1. 1: Pt lub-ham.2\n'));
    test('space needs a number', () => expectError('$hdr\n1. 1: Pt HAM-LUB\n'));
  });

  group('displace D', () {
    test('trader pays a trader', () {
      final d = only('Dt GOT-QUE.1 -t') as Displace;
      expect([d.piece, d.space, d.pay], ['t', 'GOT-QUE.1', 't']);
    });
    test('pays two (displaced merchant)', () {
      expect((only('Dt GOT-QUE.1 -tm') as Displace).pay, 'tm');
    });
    test(
        'payment is required', () => expectError('$hdr\n1. 1: Dt GOT-QUE.1\n'));
  });

  group('move M', () {
    test('steps', () {
      final m = only('M HAM-LUB.1>HAM-STA.2 GOT-QUE.3<>GOS-QUE.1') as Move;
      expect(m.steps.length, 2);
      expect(m.steps[0].swap, false);
      expect(m.steps[1].swap, true);
    });
    test('needs a step', () => expectError('$hdr\n1. 1: M\n'));
  });

  group('route C', () {
    test('plain', () {
      final c = only('C HAM-LUB') as RouteAction;
      expect(c.route, 'HAM-LUB');
      expect(c.reward, isNull);
      expect(c.draw, isNull);
    });
    test('office reward', () {
      final c = only('C HAM-LUB >HAM') as RouteAction;
      expect(c.reward!.kind, RewardKind.office);
      expect(c.reward!.city, 'HAM');
    });
    test('extra office reward', () {
      final c = only('C HAM-LUB >>HAM:t:s') as RouteAction;
      expect(c.reward!.kind, RewardKind.extraOffice);
      expect([c.reward!.piece, c.reward!.colour], ['t', 's']);
    });
    test('upgrade reward', () {
      final c = only('C GOT-QUE ^A@GOT') as RouteAction;
      expect(c.reward!.kind, RewardKind.upgrade);
      expect([c.reward!.ability, c.reward!.city], ['A', 'GOT']);
    });
    test('prestige reward', () {
      final c = only(r'C COE-WAR $2') as RouteAction;
      expect(c.reward!.kind, RewardKind.prestige);
      expect(c.reward!.level, 2);
    });
    test('draw', () {
      expect((only('C HAM-LUB >HAM =A3') as RouteAction).draw, 'A3');
    });
    test('permanent marker with args', () {
      final c =
          only('C STR-WIS >STR =EX +M2[HAM-LUB.1>HAM-STA.1]') as RouteAction;
      expect(c.permanent!.code, 'M2');
      expect(c.permanent!.args, ['HAM-LUB.1>HAM-STA.1']);
    });
    test('permanent GC', () {
      final c = only('C MAL-VIS +GC[WRN:t]') as RouteAction;
      expect(c.permanent!.args, ['WRN:t']);
    });
    test('two rewards rejected',
        () => expectError('$hdr\n1. 1: C HAM-LUB >HAM ^A@HAM\n'));
    test('reward after draw rejected',
        () => expectError('$hdr\n1. 1: C HAM-LUB =A3 >HAM\n'));
    test('unknown draw kind rejected',
        () => expectError('$hdr\n1. 1: C HAM-LUB =ZZ\n'));
    test('unknown permanent code rejected',
        () => expectError('$hdr\n1. 1: C HAM-LUB +ZZ\n'));
    test('malformed route', () => expectError('$hdr\n1. 1: C LUBHAM\n'));
  });

  group('permanent markers in detail', () {
    test('+DP takes no arguments', () {
      final c = only('C MAL-STR >MAL +DP') as RouteAction;
      expect(c.permanent!.code, 'DP');
      expect(c.permanent!.args, isEmpty);
      expectError('$hdr\n1. 1: C MAL-STR +DP[x]\n');
    });
    test('+PW with and without a lifted source', () {
      final a = only('C CAL-SOU >CAL +PW[t@CHE-CON.3,m@CHE-CON.2<LON-OXF.1]')
          as RouteAction;
      expect(a.permanent!.args, ['t@CHE-CON.3', 'm@CHE-CON.2<LON-OXF.1']);
      expect((only('C CAL-SOU +PW') as RouteAction).permanent!.args, isEmpty);
    });
    test('+P2 does not admit a board-sourced piece', () {
      expectError('$hdr\n1. 1: C DAN-MAL +P2[t@HAL-WIT.1<BRA-TAN.1]\n',
          message: 'uses pieces from the claimed route');
      expectError(
          '$hdr\n1. 1: C DAN-MAL +P2[t@HAL-WIT.1,t@HAL-WIT.2,t@HAL-WIT.3]\n',
          message: 'up to two');
    });

    test('+PW rejects three placements', () {
      expectError('$hdr\n1. 1: C CAL-SOU +PW[t@A-B.1,t@A-B.2,t@A-B.3]\n');
    });
    test('+M2 may swap', () {
      final c = only('C STR-WIS +M2[ALL-BRN.1<>ALL-BRN.2]') as RouteAction;
      expect(c.permanent!.args, ['ALL-BRN.1<>ALL-BRN.2']);
    });
    test('+P2 and +GC', () {
      expect(
          (only('C DAN-MAL +P2[t@HAL-WIT.1,m@HAL-WIT.2]') as RouteAction)
              .permanent!
              .args
              .length,
          2);
      expect((only('C MAL-VIS +GC[WRN:m]') as RouteAction).permanent!.args,
          ['WRN:m']);
    });
  });

  group('bonus B', () {
    test('plain marker', () => expect((only('B A3s') as Bonus).marker, 'A3s'));
    test('+4 gold', () => expect((only('B A4g') as Bonus).marker, 'A4g'));
    test('develop', () => expect((only('B DVs[K]') as Bonus).args, ['K']));
    test('exchange', () {
      expect((only('B EXg[HAM#1,HAM#2]') as Bonus).args, ['HAM#1', 'HAM#2']);
    });
    test('move three', () {
      final b = only('B M3s[-HAM-LUB.1,+HAM-STA.1<HAM-LUB.1]') as Bonus;
      expect(b.args.length, 2);
    });
    test('additional post has no args',
        () => expect((only('B APg') as Bonus).args, isEmpty));
    test('unknown kind', () => expectError('$hdr\n1. 1: B ZZs\n'));
    test('missing colour', () => expectError('$hdr\n1. 1: B A3\n'));
    test('develop needs an ability', () => expectError('$hdr\n1. 1: B DVs\n'));
    test('develop rejects a bad ability',
        () => expectError('$hdr\n1. 1: B DVs[Z]\n'));
    test('exchange needs two offices',
        () => expectError('$hdr\n1. 1: B EXg[HAM#1]\n'));
    test('unterminated args',
        () => expectError('$hdr\n1. 1: B EXg[HAM#1,HAM#2\n'));
  });

  group('favour F', () {
    test('tile and two markers', () {
      final f = only('F DA[EXs,A3s]') as Favour;
      expect(f.tile, 'DA');
      expect(f.markers, ['EXs', 'A3s']);
    });
    test('unknown tile', () => expectError('$hdr\n1. 1: F ZZ[EXs,A3s]\n'));
    test('needs two markers', () => expectError('$hdr\n1. 1: F DA[EXs]\n'));
  });

  group('response ( )', () {
    test('mandatory and additional', () {
      final r = parse('1. 1: Dt GOT-QUE.1 -t (2: Rt GOS-QUE.1 At GOS-QUE.2)')
          .turns
          .single
          .items[1] as Response;
      expect(r.seat, 2);
      expect(r.steps.map((s) => s.kind), ['R', 'A']);
    });
    test('additional lifted from the board', () {
      final r = parse(
              '1. 1: Dt GOT-QUE.1 -t (2: Rt GOS-QUE.1 At GOS-QUE.2<GOS-QUE.3)')
          .turns
          .single
          .items[1] as Response;
      expect(r.steps[1].from, 'GOS-QUE.3');
    });
    test('decline', () {
      final r = parse('1. 1: Dm GOT-QUE.1 -m (2: Rm GOS-QUE.1 A-)')
          .turns
          .single
          .items[1] as Response;
      expect(r.steps.last.kind, '-');
    });
    test('unterminated',
        () => expectError('$hdr\n1. 1: Dt GOT-QUE.1 -t (2: Rt GOS-QUE.1\n'));
    test('empty response',
        () => expectError('$hdr\n1. 1: Dt GOT-QUE.1 -t (2: )\n'));
  });

  group('marker placement *', () {
    test('route',
        () => expect((only('*GOS-HIL') as MarkerPlace).route, 'GOS-HIL'));
    test('malformed', () => expectError('$hdr\n1. 1: *gos\n'));
  });

  group('comments and annotations', () {
    test('brace comment is kept as an item', () {
      final items = parse('1. 1: I3t {nice} Pt HAM-LUB.1').turns.single.items;
      expect(items.whereType<Comment>().single.text, 'nice');
    });
    test('semicolon comment runs to end of line', () {
      final r = parse('1. 1: I3t ; the rest\n2. 2: I3t');
      expect(r.turns.length, 2);
    });
    test('annotation glyphs', () {
      for (final g in ['!', '?', '!!', '??', '!?', '?!']) {
        expect(parse('1. 1: Pt HAM-LUB.1$g').turns.single.items.single.note, g);
      }
    });
    test('unterminated brace comment',
        () => expectError('$hdr\n1. 1: I {oops\n'));
  });

  group('error positions', () {
    test('line and column point at the problem', () {
      const text = '[Spec "0.1.0-draft"]\n\n1. 1: I3t Px HAM-LUB.1\n';
      expectError(text, line: 3);
    });
    test('unexpected token message names it', () {
      expectError('$hdr\n1. 1: Q\n', message: 'unexpected');
    });
  });

  group('canonical writer', () {
    test('strips commentary and annotations by default', () {
      final r = parse('1. 1: I3t {note} Pt HAM-LUB.1!');
      final out = writeRecord(r);
      expect(out, isNot(contains('note')));
      expect(out, isNot(contains('!')));
    });
    test('keeps commentary on request', () {
      final r = parse('1. 1: I3t {note} Pt HAM-LUB.1!');
      final out = writeRecord(r, keepCommentary: true);
      expect(out, contains('{note}'));
      expect(out, contains('HAM-LUB.1!'));
    });
    test('is idempotent', () {
      final once =
          writeRecord(parse('1. 1: I3t  Pt   HAM-LUB.1\n\n\n2. 2:   I'));
      expect(writeRecord(parseRecord(once)), once);
    });
    test('header order is canonical', () {
      final r = parseRecord(
          '[Players "3"]\n[Board "HT-BASE-3"]\n[Spec "0.1.0-draft"]\n');
      final lines = writeRecord(r).split('\n');
      expect(lines.take(3),
          ['[Spec "0.1.0-draft"]', '[Board "HT-BASE-3"]', '[Players "3"]']);
    });
  });
}
