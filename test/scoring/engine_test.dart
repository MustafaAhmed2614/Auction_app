import 'package:bpl_auction/scoring/engine.dart';
import 'package:bpl_auction/scoring/models.dart';
import 'package:flutter_test/flutter_test.dart';

CupTeam team(String id) => CupTeam(
  id: id,
  name: 'Team $id',
  players: [for (var i = 1; i <= 4; i++) CupPlayer(id: '$id$i', name: '$id$i')],
);

final t = Tournament(
  id: 't',
  name: 'Cup',
  createdAt: 0,
  teams: [team('a'), team('b')],
);

CupMatch newMatch({int overs = 2}) => CupMatch(
  id: 'm',
  number: 1,
  firstTeamId: 'a',
  secondTeamId: 'b',
  overs: overs,
);

CupMatch setUp_(CupMatch m) {
  m.innings[0]
    ..strikerId = 'a1'
    ..nonStrikerId = 'a2'
    ..bowlerId = 'b1';
  return m;
}

CupMatch play(CupMatch m, List<int> runs) {
  for (final r in runs) {
    m = addBall(t, m, Ball(runs: r));
  }
  return m;
}

void main() {
  test('odd runs and the end of an over move the strike', () {
    var m = play(setUp_(newMatch()), [1]);
    expect(m.innings[0].strikerId, 'a2');
    m = play(m, [0, 0, 0, 0, 0]);
    expect(m.innings[0].strikerId, 'a1');
    expect(m.innings[0].bowlerId, isNull);
  });

  test('wides and no-balls add runs but not balls', () {
    var m = setUp_(newMatch());
    m = addBall(t, m, Ball(kind: BallKind.wide, runs: 1));
    m = addBall(t, m, Ball(kind: BallKind.noBall, runs: 4));
    final score = scoreOf(m, 0);
    expect(score.runs, 7);
    expect(score.balls, 0);
    expect(score.extras, 3);
    final batters = battingCard(t, m, 0);
    expect(batters.fold(0, (n, b) => n + b.runs), 4);
    expect(bowlingCard(m, 0).single.runs, 7);
  });

  test('wicket empties the right end and credits the bowler', () {
    var m = setUp_(newMatch());
    m = addBall(t, m, Ball(wicket: Dismissal.bowled));
    expect(m.innings[0].strikerId, isNull);
    expect(m.innings[0].nonStrikerId, 'a2');
    expect(bowlingCard(m, 0).single.wickets, 1);
    final out = battingCard(t, m, 0).firstWhere((b) => b.playerId == 'a1');
    expect(out.howOut, 'Bowled b b1');
  });

  test('team size sets the wicket limit and new players raise it', () {
    var m = setUp_(newMatch());
    expect(wicketLimit(t, m, 0), 3);
    final bigger = t.clone();
    bigger.teams[0].players.add(CupPlayer(id: 'late', name: 'Late'));
    expect(wicketLimit(bigger, m, 0), 4);
    for (var i = 0; i < 3; i++) {
      m = addBall(t, m, Ball(wicket: Dismissal.caught));
    }
    expect(inningsComplete(t, m, 0), isTrue);
    expect(inningsComplete(bigger, m, 0), isFalse);
  });

  test('cutting overs ends the innings and undo reopens it', () {
    var m = play(setUp_(newMatch()), [1, 1, 1, 1, 1, 1]);
    expect(currentInnings(t, m), 0);
    final cut = m.clone()..innings[0].overs = 1;
    expect(currentInnings(t, cut), 1);
  });

  test('chase, result, and undo back into the first innings', () {
    var m = play(setUp_(newMatch(overs: 1)), [4, 0, 0, 0, 0, 0]);
    expect(currentInnings(t, m), 1);
    m = play(m, [6]);
    expect(matchComplete(t, m), isTrue);
    expect(resultText(t, m), 'Team b won by 3 wickets');
    expect(addBall(t, m, Ball(runs: 1)).innings[1].balls.length, 1);

    m = undo(m);
    expect(matchComplete(t, m), isFalse);
    m = undo(m);
    expect(currentInnings(t, m), 0);
    expect(scoreOf(m, 0).balls, 5);
    // The ball that ended the over gives the bowler and strike back.
    expect(m.innings[0].bowlerId, 'b1');
    while (canUndo(m)) {
      m = undo(m);
    }
    expect(scoreOf(m, 0).runs, 0);
    expect(m.innings[0].strikerId, 'a1');
  });

  test('ending an innings by hand can be undone', () {
    final m = setUp_(newMatch())..innings[0].closed = true;
    expect(currentInnings(t, m), 1);
    expect(currentInnings(t, undo(m)), 0);
  });

  test('a changed ball changes the score', () {
    final m = play(setUp_(newMatch()), [1, 2]);
    m.innings[0].balls[0].runs = 6;
    expect(scoreOf(m, 0).runs, 8);
    m.innings[0].balls.removeAt(1);
    expect(scoreOf(m, 0).runs, 6);
  });

  test('table gives points and leaves out finals', () {
    var m = play(setUp_(newMatch(overs: 1)), [1, 1, 1, 1, 1, 1]);
    m = play(m, [0, 0, 0, 0, 0, 0]);
    final rows = pointsTable(t, [m]);
    expect(rows.first.team.id, 'a');
    expect(rows.first.points, 2);
    expect(rows.first.netRunRate, 6);
    expect(pointsTable(t, [m..countsForTable = false]).first.played, 0);
  });

  test('a match survives saving and loading', () {
    var m = setUp_(newMatch());
    m = addBall(t, m, Ball(runs: 1, wicket: Dismissal.runOut, outId: 'a2'));
    expect(CupMatch.fromJson(m.toJson()).toJson(), m.toJson());
  });

  test('batters and bowler are needed before a ball', () {
    final m = newMatch();
    expect(missingSlot(t, m), Slot.striker);
    expect(missingSlot(t, setUp_(m)), isNull);
    m.innings[0].bowlerId = null;
    expect(missingSlot(t, m), Slot.bowler);
  });

  test('removing a player keeps their name and lowers the limit', () {
    final m = addBall(t, setUp_(newMatch()), Ball(wicket: Dismissal.bowled));
    final changed = t.clone();
    // a1 is already out, so removing them changes nothing.
    changed.teams[0].players[0].removed = true;
    expect(wicketLimit(changed, m, 0), 3);
    // a2 is at the crease: one fewer wicket, and a new batter is needed.
    changed.teams[0].players[1].removed = true;
    expect(wicketLimit(changed, m, 0), 2);
    expect(changed.playerName('a2'), 'a2');
    m.innings[0].strikerId = 'a2';
    expect(missingSlot(changed, m), Slot.striker);
  });

  test('a finished match ignores later team changes', () {
    var m = play(setUp_(newMatch(overs: 1)), [1, 0, 0, 0, 0, 0]);
    for (var i = 0; i < 3; i++) {
      m = addBall(t, m, Ball(wicket: Dismissal.caught));
    }
    sealIfComplete(t, m);
    final bigger = t.clone();
    bigger.teams[1].players.add(CupPlayer(id: 'late', name: 'Late'));
    expect(matchComplete(bigger, m), isTrue);
    expect(resultText(bigger, m), 'Team a won by 1 run');
    expect(matchComplete(bigger, undo(m)), isFalse);
  });

  test('a bowler cannot bowl two overs in a row', () {
    var m = play(setUp_(newMatch(overs: 3)), [0, 0, 0, 0, 0, 0]);
    expect(restingBowlers(m, 0), {'b1'});
    m.innings[0].bowlerId = 'b1';
    expect(missingSlot(t, m), Slot.bowler);
    m.innings[0].bowlerId = 'b2';
    expect(missingSlot(t, m), isNull);
    // Over 2 by b2: b1 is free again for over 3.
    m = play(m, [0, 0, 0, 0, 0, 0]);
    expect(restingBowlers(m, 0), {'b2'});
    // Undoing back into over 2 keeps b2 bowling it.
    expect(missingSlot(t, undo(m)), isNull);
  });

  test('the toss decides who bats first', () {
    final m = newMatch();
    expect(m.needsToss, isTrue);
    m.applyToss('b', bats: true);
    expect([m.firstTeamId, m.secondTeamId], ['b', 'a']);
    expect(tossText(t, m), 'Team b won the toss and chose to bat');
    m.applyToss('b', bats: false);
    expect(m.firstTeamId, 'a');
    expect(CupMatch.fromJson(m.toJson()).tossWinner, 'b');
  });
}
