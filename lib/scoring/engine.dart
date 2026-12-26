/// Cricket rules for the manual scorer. No Flutter or Firebase in here.
library;

import 'models.dart';

class Score {
  final int runs;
  final int wickets;
  final int balls;
  final int extras;

  const Score({
    required this.runs,
    required this.wickets,
    required this.balls,
    required this.extras,
  });

  String get overs => oversText(balls);
  double get runRate => balls == 0 ? 0 : runs * 6 / balls;
}

String oversText(int balls) => '${balls ~/ 6}.${balls % 6}';

int ballRuns(CupMatch match, Ball ball) =>
    ball.runs + (ball.isWideOrNoBall ? match.extraRun : 0);

Score scoreOf(CupMatch match, int i) {
  var runs = 0, wickets = 0, balls = 0, extras = 0;
  for (final ball in match.innings[i].balls) {
    final total = ballRuns(match, ball);
    runs += total;
    if (ball.wicket != null) wickets++;
    if (ball.isLegal) balls++;
    if (ball.kind == BallKind.wide ||
        ball.kind == BallKind.bye ||
        ball.kind == BallKind.legBye ||
        ball.kind == BallKind.adjust) {
      extras += total;
    } else if (ball.kind == BallKind.noBall) {
      extras += match.extraRun;
    }
  }
  return Score(runs: runs, wickets: wickets, balls: balls, extras: extras);
}

/// Wickets that end innings [i].
int wicketLimit(Tournament t, CupMatch match, int i) {
  if (match.wickets != null) return match.wickets!;
  final innings = match.innings[i];
  if (innings.limit != null) return innings.limit!;
  final players = t.team(match.battingTeamId(i)).players;
  if (players.length < 2) return 10;
  // Someone who left still counts if they were already out in this innings.
  final out = {for (final b in innings.balls) b.outId};
  final count = players.where((p) => !p.removed || out.contains(p.id)).length;
  final limit = match.lastManBats ? count : count - 1;
  return limit < 1 ? 1 : limit;
}

/// Keeps the wicket limits of a finished match as they are now.
void sealIfComplete(Tournament t, CupMatch match) {
  if (!matchComplete(t, match)) return;
  for (var i = 0; i < 2; i++) {
    match.innings[i].limit ??= wicketLimit(t, match, i);
  }
}

enum Slot { striker, nonStriker, bowler }

/// Who bowled the over before the one about to be bowled, or being bowled.
/// Nobody may bowl two overs in a row, so they cannot bowl now.
Set<String> restingBowlers(CupMatch match, int i) {
  final innings = match.innings[i];
  final current = scoreOf(match, i).balls ~/ 6;
  if (current == 0) return {};
  return {
    for (final index in oversOf(innings)[current - 1])
      if (innings.balls[index].bowlerId != null) innings.balls[index].bowlerId!,
  };
}

/// The first choice still to be made before the next ball, or null if ready.
Slot? missingSlot(Tournament t, CupMatch match) {
  final i = currentInnings(t, match);
  final innings = match.innings[i];
  bool empty(String? id) => id == null || t.isRemoved(id);

  if (empty(innings.strikerId)) return Slot.striker;
  if (empty(innings.nonStrikerId)) {
    // With "last player bats alone" there may be nobody left for this end.
    final out = {for (final b in innings.balls) b.outId};
    final left = t
        .team(match.battingTeamId(i))
        .activePlayers
        .where((p) => !out.contains(p.id) && p.id != innings.strikerId);
    if (!match.lastManBats || left.isNotEmpty) return Slot.nonStriker;
  }
  if (empty(innings.bowlerId) ||
      restingBowlers(match, i).contains(innings.bowlerId)) {
    return Slot.bowler;
  }
  return null;
}

/// Runs the side batting second needs to win.
int targetOf(CupMatch match) => match.target ?? scoreOf(match, 0).runs + 1;

bool inningsComplete(Tournament t, CupMatch match, int i) {
  final innings = match.innings[i];
  // Once the chase has begun the first innings stays finished.
  if (i == 0 && match.innings[1].balls.isNotEmpty) return true;
  if (innings.closed) return true;
  final score = scoreOf(match, i);
  if (score.wickets >= wicketLimit(t, match, i)) return true;
  if (score.balls >= innings.overs * 6) return true;
  return i == 1 && score.runs >= targetOf(match);
}

int currentInnings(Tournament t, CupMatch match) =>
    inningsComplete(t, match, 0) ? 1 : 0;

bool matchComplete(Tournament t, CupMatch match) =>
    match.result != null ||
    (inningsComplete(t, match, 0) && inningsComplete(t, match, 1));

/// Winning team id, [CupMatch.tie], [CupMatch.noResult], or null if unfinished.
String? resultOf(Tournament t, CupMatch match) {
  if (match.result != null) return match.result;
  if (!matchComplete(t, match)) return null;
  final chase = scoreOf(match, 1).runs;
  final target = targetOf(match);
  if (chase >= target) return match.secondTeamId;
  if (chase == target - 1) return CupMatch.tie;
  return match.firstTeamId;
}

String resultText(Tournament t, CupMatch match) {
  final result = resultOf(t, match);
  if (result == null) return '';
  if (result == CupMatch.tie) return 'Match tied';
  if (result == CupMatch.noResult) return 'No result';
  final name = t.team(result).name;
  if (match.result != null) return '$name won';
  if (result == match.secondTeamId) {
    final left = wicketLimit(t, match, 1) - scoreOf(match, 1).wickets;
    return '$name won by $left wicket${left == 1 ? '' : 's'}';
  }
  final margin = targetOf(match) - 1 - scoreOf(match, 1).runs;
  return '$name won by $margin run${margin == 1 ? '' : 's'}';
}

/// "Block A won the toss and chose to bat", or empty if there was no toss.
String tossText(Tournament t, CupMatch match) {
  final winner = match.tossWinner;
  if (winner == null) return '';
  final choice = winner == match.firstTeamId ? 'bat' : 'bowl';
  return '${t.team(winner).name} won the toss and chose to $choice';
}

/// Adds [ball] to the current innings, filling in who was involved and moving
/// the strike. Returns a new match; [match] is not changed.
CupMatch addBall(Tournament t, CupMatch match, Ball ball) {
  if (matchComplete(t, match)) return match;
  final next = match.clone();
  final innings = next.innings[currentInnings(t, next)];
  if (ball.kind != BallKind.adjust) {
    ball.strikerId = innings.strikerId;
    ball.nonStrikerId = innings.nonStrikerId;
    ball.bowlerId = innings.bowlerId;
    if (ball.wicket != null) ball.outId ??= innings.strikerId;
  }
  innings.balls.add(ball);
  if (ball.kind == BallKind.adjust) return next;

  var striker = innings.strikerId;
  var other = innings.nonStrikerId;
  if (ball.runs.isOdd) (striker, other) = (other, striker);
  if (ball.wicket != null) {
    if (ball.outId != null && ball.outId == other) {
      other = null;
    } else {
      striker = null;
    }
  }
  final legal = innings.balls.where((b) => b.isLegal).length;
  if (ball.isLegal && legal % 6 == 0) {
    (striker, other) = (other, striker);
    innings.bowlerId = null;
  }
  innings.strikerId = striker;
  innings.nonStrikerId = other;
  return next;
}

bool canUndo(CupMatch match) => match.result != null || match.hasStarted;

/// Takes back the last thing that happened: a hand-set result, the end of an
/// innings, or a ball.
CupMatch undo(CupMatch match) {
  final next = match.clone();
  for (final innings in next.innings) {
    innings.limit = null;
  }
  if (next.result != null) {
    next.result = null;
    return next;
  }
  for (final innings in next.innings.reversed) {
    if (innings.closed) {
      innings.closed = false;
      return next;
    }
    if (innings.balls.isNotEmpty) {
      final ball = innings.balls.removeLast();
      if (ball.kind != BallKind.adjust) {
        innings.strikerId = ball.strikerId;
        innings.nonStrikerId = ball.nonStrikerId;
        innings.bowlerId = ball.bowlerId;
      }
      return next;
    }
  }
  return next;
}

class Batting {
  final String playerId;
  int runs = 0;
  int balls = 0;
  int fours = 0;
  int sixes = 0;
  String? howOut;
  Batting(this.playerId);
  double get strikeRate => balls == 0 ? 0 : runs * 100 / balls;
}

class Bowling {
  final String playerId;
  int balls = 0;
  int runs = 0;
  int wickets = 0;
  Bowling(this.playerId);
  String get overs => oversText(balls);
  double get economy => balls == 0 ? 0 : runs * 6 / balls;
}

/// Batters in the order they first appeared.
List<Batting> battingCard(Tournament t, CupMatch match, int i) {
  final card = <String, Batting>{};
  Batting row(String id) => card.putIfAbsent(id, () => Batting(id));

  for (final ball in match.innings[i].balls) {
    if (ball.kind == BallKind.adjust) continue;
    final striker = ball.strikerId;
    if (striker != null) {
      final batting = row(striker);
      if (ball.kind != BallKind.wide) batting.balls++;
      if (ball.kind == BallKind.run || ball.kind == BallKind.noBall) {
        batting.runs += ball.runs;
        if (ball.runs == 4) batting.fours++;
        if (ball.runs == 6) batting.sixes++;
      }
    }
    if (ball.nonStrikerId != null) row(ball.nonStrikerId!);
    if (ball.wicket != null && ball.outId != null) {
      final bowler = ball.wicket!.creditsBowler && ball.bowlerId != null
          ? ' b ${t.playerName(ball.bowlerId)}'
          : '';
      row(ball.outId!).howOut = '${ball.wicket!.label}$bowler';
    }
  }
  final innings = match.innings[i];
  if (innings.strikerId != null) row(innings.strikerId!);
  if (innings.nonStrikerId != null) row(innings.nonStrikerId!);
  return card.values.toList();
}

List<Bowling> bowlingCard(CupMatch match, int i) {
  final card = <String, Bowling>{};
  for (final ball in match.innings[i].balls) {
    final id = ball.bowlerId;
    if (id == null || ball.kind == BallKind.adjust) continue;
    final bowling = card.putIfAbsent(id, () => Bowling(id));
    if (ball.isLegal) bowling.balls++;
    if (ball.kind == BallKind.run || ball.isWideOrNoBall) {
      bowling.runs += ballRuns(match, ball);
    }
    if (ball.wicket?.creditsBowler ?? false) bowling.wickets++;
  }
  return card.values.toList();
}

/// Ball numbers grouped by over, for the "this over" strip and the ball list.
List<List<int>> oversOf(CupInnings innings) {
  final overs = <List<int>>[];
  var legal = 0;
  for (var index = 0; index < innings.balls.length; index++) {
    final over = legal ~/ 6;
    while (overs.length <= over) {
      overs.add([]);
    }
    overs[over].add(index);
    if (innings.balls[index].isLegal) legal++;
  }
  return overs;
}

String ballText(Ball ball) {
  final runs = ball.runs;
  final plus = runs == 0 ? '' : '+$runs';
  final text = switch (ball.kind) {
    BallKind.run => ball.wicket != null && runs == 0 ? '' : '$runs',
    BallKind.wide => 'Wd$plus',
    BallKind.noBall => 'Nb$plus',
    BallKind.bye => 'B$runs',
    BallKind.legBye => 'Lb$runs',
    BallKind.adjust => runs >= 0 ? '+$runs' : '$runs',
  };
  if (ball.wicket == null) return text;
  return text.isEmpty ? 'W' : '${text}W';
}

class Standing {
  final CupTeam team;
  int played = 0;
  int won = 0;
  int lost = 0;
  int tied = 0;
  int runsFor = 0;
  int ballsFaced = 0;
  int runsAgainst = 0;
  int ballsBowled = 0;
  Standing(this.team);

  int get points => won * 2 + tied;

  double get netRunRate =>
      (ballsFaced == 0 ? 0 : runsFor * 6 / ballsFaced) -
      (ballsBowled == 0 ? 0 : runsAgainst * 6 / ballsBowled);
}

List<Standing> pointsTable(Tournament t, List<CupMatch> matches) {
  final rows = {for (final team in t.teams) team.id: Standing(team)};
  for (final match in matches) {
    if (!match.countsForTable) continue;
    final result = resultOf(t, match);
    final first = rows[match.firstTeamId];
    final second = rows[match.secondTeamId];
    if (result == null || first == null || second == null) continue;

    first.played++;
    second.played++;
    if (result == match.firstTeamId) {
      first.won++;
      second.lost++;
    } else if (result == match.secondTeamId) {
      second.won++;
      first.lost++;
    } else {
      first.tied++;
      second.tied++;
    }
    if (result == CupMatch.noResult) continue;

    for (var i = 0; i < 2; i++) {
      final score = scoreOf(match, i);
      // A side bowled out is counted as using all its overs.
      final balls = score.wickets >= wicketLimit(t, match, i)
          ? match.innings[i].overs * 6
          : score.balls;
      final batting = i == 0 ? first : second;
      final bowling = i == 0 ? second : first;
      batting.runsFor += score.runs;
      batting.ballsFaced += balls;
      bowling.runsAgainst += score.runs;
      bowling.ballsBowled += balls;
    }
  }
  return rows.values.toList()..sort((a, b) {
    final points = b.points.compareTo(a.points);
    return points != 0 ? points : b.netRunRate.compareTo(a.netRunRate);
  });
}

/// Total runs and wickets per player across the tournament.
({List<Batting> batting, List<Bowling> bowling}) tournamentStats(
  Tournament t,
  List<CupMatch> matches,
) {
  final batting = <String, Batting>{};
  final bowling = <String, Bowling>{};
  for (final match in matches) {
    for (var i = 0; i < 2; i++) {
      for (final row in battingCard(t, match, i)) {
        final total = batting.putIfAbsent(
          row.playerId,
          () => Batting(row.playerId),
        );
        total.runs += row.runs;
        total.balls += row.balls;
        total.fours += row.fours;
        total.sixes += row.sixes;
      }
      for (final row in bowlingCard(match, i)) {
        final total = bowling.putIfAbsent(
          row.playerId,
          () => Bowling(row.playerId),
        );
        total.balls += row.balls;
        total.runs += row.runs;
        total.wickets += row.wickets;
      }
    }
  }
  return (
    batting: batting.values.toList()..sort((a, b) => b.runs.compareTo(a.runs)),
    bowling: bowling.values.toList()
      ..sort((a, b) {
        final wickets = b.wickets.compareTo(a.wickets);
        return wickets != 0 ? wickets : a.economy.compareTo(b.economy);
      }),
  );
}

/// Whether a player appears anywhere in these matches.
bool playerUsed(String playerId, List<CupMatch> matches) => matches.any(
  (m) => m.innings.any(
    (i) =>
        i.strikerId == playerId ||
        i.nonStrikerId == playerId ||
        i.bowlerId == playerId ||
        i.balls.any(
          (b) =>
              b.strikerId == playerId ||
              b.nonStrikerId == playerId ||
              b.bowlerId == playerId ||
              b.outId == playerId,
        ),
  ),
);

/// Every pair of teams once.
List<(String, String)> roundRobin(List<CupTeam> teams) => [
  for (var i = 0; i < teams.length; i++)
    for (var j = i + 1; j < teams.length; j++) (teams[i].id, teams[j].id),
];
