/// Data for the manual cricket scorer. A match keeps every ball, so the score,
/// scorecard and table are always worked out from that list.
library;

class CupPlayer {
  final String id;
  String name;

  /// Left the team after playing: hidden from pickers, name stays on cards.
  bool removed;

  CupPlayer({required this.id, required this.name, this.removed = false});

  factory CupPlayer.fromJson(Map<String, dynamic> json) => CupPlayer(
    id: json['id'] as String,
    name: json['name'] as String,
    removed: json['removed'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'removed': removed};
}

class CupTeam {
  final String id;
  String name;
  List<CupPlayer> players;

  CupTeam({required this.id, required this.name, List<CupPlayer>? players})
    : players = players ?? [];

  List<CupPlayer> get activePlayers => [
    for (final p in players)
      if (!p.removed) p,
  ];

  factory CupTeam.fromJson(Map<String, dynamic> json) => CupTeam(
    id: json['id'] as String,
    name: json['name'] as String,
    players: _list(json['players'], CupPlayer.fromJson),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'players': players.map((p) => p.toJson()).toList(),
  };
}

class Tournament {
  final String id;
  String name;
  int overs;
  final int createdAt;
  List<CupTeam> teams;

  Tournament({
    required this.id,
    required this.name,
    this.overs = 6,
    required this.createdAt,
    List<CupTeam>? teams,
  }) : teams = teams ?? [];

  CupTeam team(String id) => teams.firstWhere(
    (t) => t.id == id,
    orElse: () => CupTeam(id: id, name: 'Deleted team'),
  );

  bool isRemoved(String? id) =>
      teams.any((t) => t.players.any((p) => p.id == id && p.removed));

  String playerName(String? id) {
    if (id == null) return 'Unknown';
    for (final t in teams) {
      for (final p in t.players) {
        if (p.id == id) return p.name;
      }
    }
    return 'Unknown';
  }

  Tournament clone() => Tournament.fromJson(toJson());

  factory Tournament.fromJson(Map<String, dynamic> json) => Tournament(
    id: json['id'] as String,
    name: json['name'] as String,
    overs: json['overs'] as int? ?? 6,
    createdAt: json['createdAt'] as int? ?? 0,
    teams: _list(json['teams'], CupTeam.fromJson),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'overs': overs,
    'createdAt': createdAt,
    'teams': teams.map((t) => t.toJson()).toList(),
  };
}

enum BallKind {
  /// A normal legal ball; runs are off the bat.
  run,
  wide,
  noBall,
  bye,
  legBye,

  /// Bonus or penalty runs that are not a ball. May be negative.
  adjust,
}

enum Dismissal {
  bowled('Bowled'),
  caught('Caught'),
  runOut('Run out'),
  stumped('Stumped'),
  lbw('LBW'),
  hitWicket('Hit wicket'),
  other('Other');

  final String label;
  const Dismissal(this.label);

  bool get creditsBowler => this != runOut && this != other;
}

class Ball {
  BallKind kind;

  /// Runs hit or run. The automatic wide / no-ball run is not included.
  int runs;
  Dismissal? wicket;
  String? outId;
  String? strikerId;
  String? nonStrikerId;
  String? bowlerId;

  Ball({
    this.kind = BallKind.run,
    this.runs = 0,
    this.wicket,
    this.outId,
    this.strikerId,
    this.nonStrikerId,
    this.bowlerId,
  });

  bool get isLegal =>
      kind == BallKind.run || kind == BallKind.bye || kind == BallKind.legBye;

  bool get isWideOrNoBall => kind == BallKind.wide || kind == BallKind.noBall;

  Ball clone() => Ball.fromJson(toJson());

  factory Ball.fromJson(Map<String, dynamic> json) => Ball(
    kind: BallKind.values.byName(json['k'] as String),
    runs: json['r'] as int? ?? 0,
    wicket: json['w'] == null
        ? null
        : Dismissal.values.byName(json['w'] as String),
    outId: json['o'] as String?,
    strikerId: json['s'] as String?,
    nonStrikerId: json['n'] as String?,
    bowlerId: json['b'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'k': kind.name,
    'r': runs,
    'w': wicket?.name,
    'o': outId,
    's': strikerId,
    'n': nonStrikerId,
    'b': bowlerId,
  };
}

class CupInnings {
  List<Ball> balls;
  int overs;

  /// Ended by hand (declared, bad light, ...).
  bool closed;

  /// Wicket limit kept once the match is over, so later team changes do not
  /// alter a finished result.
  int? limit;

  /// Who is set up to face and bowl the next ball.
  String? strikerId;
  String? nonStrikerId;
  String? bowlerId;

  CupInnings({
    required this.overs,
    List<Ball>? balls,
    this.closed = false,
    this.limit,
    this.strikerId,
    this.nonStrikerId,
    this.bowlerId,
  }) : balls = balls ?? [];

  factory CupInnings.fromJson(Map<String, dynamic> json) => CupInnings(
    overs: json['overs'] as int? ?? 6,
    balls: _list(json['balls'], Ball.fromJson),
    closed: json['closed'] as bool? ?? false,
    limit: json['limit'] as int?,
    strikerId: json['s'] as String?,
    nonStrikerId: json['n'] as String?,
    bowlerId: json['b'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'overs': overs,
    'balls': balls.map((b) => b.toJson()).toList(),
    'closed': closed,
    'limit': limit,
    's': strikerId,
    'n': nonStrikerId,
    'b': bowlerId,
  };
}

class CupMatch {
  final String id;
  int number;
  String title;

  /// The team batting first, then the team batting second.
  String firstTeamId;
  String secondTeamId;

  /// Finals and friendlies are left out of the points table.
  bool countsForTable;

  /// Team that won the toss, or null if the toss has not been done.
  String? tossWinner;

  /// Wickets that end an innings. Null means work it out from the team size.
  int? wickets;
  bool lastManBats;

  /// Runs given for a wide or no-ball.
  int extraRun;

  /// Target set by hand for the chase, for example after cutting overs.
  int? target;

  /// Result set by hand: a team id, [tie] or [noResult].
  String? result;

  /// Goes up on every save, so an older copy never replaces a newer one.
  int revision;

  /// Always two: the first and second innings.
  List<CupInnings> innings;

  static const tie = 'tie';
  static const noResult = 'none';

  CupMatch({
    required this.id,
    required this.number,
    this.title = '',
    required this.firstTeamId,
    required this.secondTeamId,
    this.countsForTable = true,
    this.tossWinner,
    this.wickets,
    this.lastManBats = false,
    this.extraRun = 1,
    this.target,
    this.result,
    this.revision = 0,
    int overs = 6,
    List<CupInnings>? innings,
  }) : innings =
           innings ?? [CupInnings(overs: overs), CupInnings(overs: overs)];

  String get label => title.isEmpty ? 'Match $number' : title;

  bool get needsToss => tossWinner == null && !hasStarted && result == null;

  /// Records the toss and puts the batting side first.
  void applyToss(String winnerId, {required bool bats}) {
    final other = winnerId == firstTeamId ? secondTeamId : firstTeamId;
    tossWinner = winnerId;
    firstTeamId = bats ? winnerId : other;
    secondTeamId = bats ? other : winnerId;
    innings = [for (final i in innings) CupInnings(overs: i.overs)];
  }

  bool get hasStarted => innings.any((i) => i.balls.isNotEmpty || i.closed);

  String battingTeamId(int i) => i == 0 ? firstTeamId : secondTeamId;

  String bowlingTeamId(int i) => i == 0 ? secondTeamId : firstTeamId;

  CupMatch clone() => CupMatch.fromJson(toJson());

  factory CupMatch.fromJson(Map<String, dynamic> json) => CupMatch(
    id: json['id'] as String,
    number: json['number'] as int,
    title: json['title'] as String? ?? '',
    firstTeamId: json['first'] as String,
    secondTeamId: json['second'] as String,
    countsForTable: json['counts'] as bool? ?? true,
    tossWinner: json['toss'] as String?,
    wickets: json['wickets'] as int?,
    lastManBats: json['lastMan'] as bool? ?? false,
    extraRun: json['extraRun'] as int? ?? 1,
    target: json['target'] as int?,
    result: json['result'] as String?,
    revision: json['rev'] as int? ?? 0,
    innings: _list(json['innings'], CupInnings.fromJson),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'number': number,
    'title': title,
    'first': firstTeamId,
    'second': secondTeamId,
    'counts': countsForTable,
    'toss': tossWinner,
    'wickets': wickets,
    'lastMan': lastManBats,
    'extraRun': extraRun,
    'target': target,
    'result': result,
    'rev': revision,
    'innings': innings.map((i) => i.toJson()).toList(),
  };
}

List<T> _list<T>(Object? raw, T Function(Map<String, dynamic>) read) => [
  for (final item in (raw as List?) ?? const [])
    read(Map<String, dynamic>.from(item as Map)),
];
