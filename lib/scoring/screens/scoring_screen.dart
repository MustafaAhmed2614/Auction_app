import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../providers/auth_provider.dart';
import '../engine.dart';
import '../models.dart';
import '../repository.dart';
import 'ball_editor.dart';
import 'common.dart';
import 'match_form.dart';
import 'player_picker.dart';
import 'team_screen.dart';
import 'toss_card.dart';
import '../../theme.dart';

class ScoringScreen extends ConsumerStatefulWidget {
  final String tournamentId;
  final String matchId;

  const ScoringScreen({
    super.key,
    required this.tournamentId,
    required this.matchId,
  });

  @override
  ConsumerState<ScoringScreen> createState() => _ScoringScreenState();
}

class _ScoringScreenState extends ConsumerState<ScoringScreen> {
  /// The latest copy of the match, ahead of the database while saving.
  CupMatch? _match;
  Tournament? _t;

  /// What the next tapped number means.
  BallKind _kind = BallKind.run;

  ScoringRepository get _repo => ref.read(scoringRepositoryProvider);

  void _update(CupMatch next) {
    sealIfComplete(_t!, next);
    next.revision = _match!.revision + 1;
    setState(() => _match = next);
    save(context, _repo.saveMatch(widget.tournamentId, next));
  }

  void _edit(void Function(CupMatch match) change) {
    final next = _match!.clone();
    change(next);
    _update(next);
  }

  /// Opens the picker for whoever is missing. True if the ball can be scored.
  bool _ready() {
    final slot = missingSlot(_t!, _match!);
    if (slot == null) return true;
    _pick(slot);
    return false;
  }

  void _ball(Ball ball) {
    HapticFeedback.lightImpact();
    _update(addBall(_t!, _match!, ball));
    setState(() => _kind = BallKind.run);
  }

  Future<void> _wicket() async {
    if (!_ready()) return;
    final match = _match!;
    final innings = match.innings[currentInnings(_t!, match)];
    final kind = _kind;
    final result = await showModalBottomSheet<(Dismissal, int, String?)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _WicketSheet(
        batters: [
          for (final id in [innings.strikerId, innings.nonStrikerId])
            if (id != null) (id: id, name: _t!.playerName(id)),
        ],
      ),
    );
    if (result == null || !mounted) return;
    final (dismissal, runs, outId) = result;
    _ball(Ball(kind: kind, runs: runs, wicket: dismissal, outId: outId));
  }

  Future<void> _pick(Slot slot) async {
    final t = _t!;
    final match = _match!;
    final i = currentInnings(t, match);
    final innings = match.innings[i];
    final bowling = slot == Slot.bowler;
    final teamId = bowling ? match.bowlingTeamId(i) : match.battingTeamId(i);
    final out = {
      for (final ball in innings.balls)
        if (ball.wicket != null) ball.outId,
    };
    final current = switch (slot) {
      Slot.striker => innings.strikerId,
      Slot.nonStriker => innings.nonStrikerId,
      Slot.bowler => innings.bowlerId,
    };
    final other = switch (slot) {
      Slot.striker => innings.nonStrikerId,
      Slot.nonStriker => innings.strikerId,
      Slot.bowler => null,
    };

    final resting = bowling ? restingBowlers(match, i) : <String>{};

    final choice = await pickPlayer(
      context,
      title: switch (slot) {
        Slot.striker => 'Who is batting?',
        Slot.nonStriker => 'Who is at the other end?',
        Slot.bowler =>
          resting.isEmpty
              ? 'Who is bowling?'
              : 'Who is bowling? Not ${resting.map(t.playerName).join(' or ')}, '
                    'they bowled the last over',
      },
      players: [
        for (final p in t.team(teamId).activePlayers)
          if (bowling
              ? !resting.contains(p.id)
              : !out.contains(p.id) && p.id != other)
            p,
      ],
      selected: current,
    );
    if (choice == null || !mounted) return;

    var id = choice.id;
    if (choice.newName != null) {
      final player = CupPlayer(id: const Uuid().v4(), name: choice.newName!);
      final next = _t!.clone();
      next.teams.firstWhere((x) => x.id == teamId).players.add(player);
      setState(() => _t = next);
      save(context, _repo.saveTournament(next));
      id = player.id;
    }
    _edit((m) {
      final innings = m.innings[i];
      switch (slot) {
        case Slot.striker:
          innings.strikerId = id;
        case Slot.nonStriker:
          innings.nonStrikerId = id;
        case Slot.bowler:
          innings.bowlerId = id;
      }
    });
  }

  Future<void> _menu(String choice) async {
    final t = _t!;
    final match = _match!;
    switch (choice) {
      case 'settings':
        final next = await showMatchForm(context, t, match: match);
        if (next == null || !mounted) return;
        // Work the wicket limits out again with the new settings.
        for (final innings in next.innings) {
          innings.limit = null;
        }
        _update(next);
      case 'bonus':
        final runs = int.tryParse(
          await askText(
                context,
                'Bonus or penalty runs',
                hint: '5, or -5 to take away',
              ) ??
              '',
        );
        if (runs != null && runs != 0 && mounted) {
          _ball(Ball(kind: BallKind.adjust, runs: runs));
        }
      case 'end':
        final i = currentInnings(t, match);
        _edit((m) => m.innings[i].closed = true);
      case 'result':
        final result = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('Set result by hand'),
            children: [
              for (final (value, label) in [
                (match.firstTeamId, '${t.team(match.firstTeamId).name} won'),
                (match.secondTeamId, '${t.team(match.secondTeamId).name} won'),
                (CupMatch.tie, 'Tied'),
                (CupMatch.noResult, 'No result / abandoned'),
              ])
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, value),
                  child: Text(label),
                ),
            ],
          ),
        );
        if (result != null && mounted) _edit((m) => m.result = result);
      case 'team1' || 'team2':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TeamScreen(
              tournamentId: t.id,
              teamId: choice == 'team1'
                  ? match.firstTeamId
                  : match.secondTeamId,
            ),
          ),
        );
      case 'reset':
        final yes = await confirm(
          context,
          'Reset match?',
          'Every ball in this match will be erased.',
          action: 'Reset',
        );
        if (yes && mounted) {
          _edit((m) {
            m.result = null;
            m.target = null;
            m.tossWinner = null;
            m.innings = [for (final i in m.innings) CupInnings(overs: i.overs)];
          });
        }
      case 'delete':
        final yes = await confirm(
          context,
          'Delete ${match.label}?',
          'The match and its score will be gone for good.',
        );
        if (yes && mounted) {
          save(context, _repo.deleteMatch(t.id, match.id));
          Navigator.pop(context);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(isAdminProvider);
    final remoteT = ref
        .watch(tournamentsProvider)
        .value
        ?.where((t) => t.id == widget.tournamentId)
        .firstOrNull;
    final remote = ref
        .watch(cupMatchesProvider(widget.tournamentId))
        .value
        ?.where((m) => m.id == widget.matchId)
        .firstOrNull;
    if (remoteT != null) _t = remoteT;
    if (remote != null &&
        (_match == null || remote.revision >= _match!.revision)) {
      _match = remote;
    }

    final t = _t;
    final match = _match;
    if (t == null || match == null) {
      return const CupScaffold(
        title: 'Match',
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final done = matchComplete(t, match);
    return DefaultTabController(
      length: 3,
      child: CupScaffold(
        title: match.label,
        actions: [
          if (isAdmin) ...[
            IconButton(
              tooltip: 'Match settings and overs',
              icon: const Icon(Icons.tune),
              onPressed: () => _menu('settings'),
            ),
            PopupMenuButton<String>(
              onSelected: _menu,
              itemBuilder: (_) => [
                if (!done) ...const [
                  PopupMenuItem(
                    value: 'bonus',
                    child: Text('Bonus / penalty runs'),
                  ),
                  PopupMenuItem(value: 'end', child: Text('End this innings')),
                ],
                const PopupMenuItem(
                  value: 'result',
                  child: Text('Set result by hand'),
                ),
                PopupMenuItem(
                  value: 'team1',
                  child: Text('Edit ${t.team(match.firstTeamId).name}'),
                ),
                PopupMenuItem(
                  value: 'team2',
                  child: Text('Edit ${t.team(match.secondTeamId).name}'),
                ),
                const PopupMenuItem(value: 'reset', child: Text('Reset match')),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete match'),
                ),
              ],
            ),
          ],
        ],
        bottom: const TabBar(
          indicatorColor: gold,
          labelColor: gold,
          tabs: [
            Tab(text: 'Score'),
            Tab(text: 'Scorecard'),
            Tab(text: 'Balls'),
          ],
        ),
        body: TabBarView(
          children: [
            _scoreTab(t, match, isAdmin, done),
            _scorecardTab(t, match),
            _ballsTab(t, match, isAdmin),
          ],
        ),
      ),
    );
  }

  Widget _scoreTab(Tournament t, CupMatch match, bool isAdmin, bool done) {
    final i = currentInnings(t, match);
    final innings = match.innings[i];
    final score = scoreOf(match, i);
    final overs = oversOf(innings);
    // Show a fresh, empty strip when the last over is finished.
    final overDone = score.balls > 0 && score.balls % 6 == 0;
    final thisOver =
        overs.isEmpty || (overDone && overs.length * 6 == score.balls)
        ? const <int>[]
        : overs.last;

    final top = ListView(
      padding: const EdgeInsets.all(8),
      children: [
        _header(t, match, i, score, done),
        if (isAdmin && match.needsToss)
          TossCard(
            teams: [t.team(match.firstTeamId), t.team(match.secondTeamId)],
            onDone: (winner, bats) =>
                _edit((m) => m.applyToss(winner, bats: bats)),
          ),
        if (match.tossWinner != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  tossText(t, match),
                  style: const TextStyle(color: inkSoft, fontSize: 12),
                ),
                if (isAdmin && !match.hasStarted)
                  TextButton(
                    onPressed: () => _edit((m) => m.tossWinner = null),
                    child: const Text('Redo toss'),
                  ),
              ],
            ),
          ),
        if (!done && !(isAdmin && match.needsToss))
          _players(t, match, i, isAdmin),
        const SizedBox(height: 4),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              const Center(child: Text('This over  ')),
              for (final index in thisOver) _dot(innings.balls[index]),
            ],
          ),
        ),
      ],
    );
    // Nothing to score until the toss is done.
    if (!isAdmin || match.needsToss) return top;

    // The buttons stay at the bottom, within reach, while the rest scrolls.
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          Expanded(child: top),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: constraints.maxHeight * 0.7),
            child: Material(
              color: Colors.white,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!done && missingSlot(t, match) != null)
                      const Text(
                        'Select both batters and the bowler to score',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: warnOrange),
                      ),
                    if (!done) _pad(),
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: FilledButton.tonalIcon(
                        onPressed: canUndo(match)
                            ? () => _update(undo(_match!))
                            : null,
                        icon: const Icon(Icons.undo),
                        label: const Text('Undo'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          backgroundColor: lineBlue,
                          foregroundColor: ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(Tournament t, CupMatch match, int i, Score score, bool done) {
    final ballsLeft = match.innings[i].overs * 6 - score.balls;
    final need = targetOf(match) - score.runs;
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          children: [
            Text(
              '${t.team(match.battingTeamId(i)).name} batting',
              style: const TextStyle(fontSize: 14),
            ),
            FittedBox(
              child: Text(
                '${score.runs}/${score.wickets}',
                style: const TextStyle(
                  color: gold,
                  fontSize: 40,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(
              'Overs ${score.overs} / ${match.innings[i].overs}'
              '   ·   RR ${score.runRate.toStringAsFixed(1)}'
              '   ·   Wkts left ${(wicketLimit(t, match, i) - score.wickets).clamp(0, 99)}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: inkSoft),
            ),
            if (i == 1 && !done) ...[
              const SizedBox(height: 2),
              Text(
                'Target ${targetOf(match)} · need $need from $ballsLeft balls',
                style: const TextStyle(
                  color: winGreen,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
            if (done) ...[
              const SizedBox(height: 2),
              Text(
                resultText(t, match),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: winGreen,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dot(Ball ball) => Container(
    margin: const EdgeInsets.only(right: 6),
    width: 48,
    height: 36,
    padding: const EdgeInsets.symmetric(horizontal: 4),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      color: ball.wicket != null
          ? Colors.redAccent
          : ball.kind == BallKind.run && ball.runs == 4
          ? const Color(0xFF00BFA5)
          : ball.kind == BallKind.run && ball.runs >= 6
          ? Colors.deepPurpleAccent
          : lineBlue,
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        ballText(ball),
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color:
              ball.wicket != null ||
                  (ball.kind == BallKind.run && ball.runs >= 4)
              ? Colors.white
              : ink,
        ),
      ),
    ),
  );

  Widget _players(Tournament t, CupMatch match, int i, bool isAdmin) {
    final innings = match.innings[i];
    final batting = {for (final b in battingCard(t, match, i)) b.playerId: b};
    final bowling = {for (final b in bowlingCard(match, i)) b.playerId: b};

    String batter(String? id) {
      if (id == null || t.isRemoved(id)) return 'Select batter';
      final row = batting[id];
      return '${t.playerName(id)}  ${row?.runs ?? 0} (${row?.balls ?? 0})';
    }

    Widget tile(String role, String text, Slot slot, {bool active = false}) =>
        ListTile(
          dense: true,
          visualDensity: const VisualDensity(vertical: -4),
          leading: Icon(
            slot == Slot.bowler ? Icons.sports_baseball : Icons.sports_cricket,
            color: active ? gold : inkSoft,
          ),
          title: Text(text),
          trailing: Text(
            role,
            style: const TextStyle(color: inkSoft, fontSize: 11),
          ),
          onTap: isAdmin ? () => _pick(slot) : null,
        );

    final bowler = bowling[innings.bowlerId];
    return Card(
      child: Column(
        children: [
          tile(
            'On strike',
            batter(innings.strikerId),
            Slot.striker,
            active: true,
          ),
          tile('Other end', batter(innings.nonStrikerId), Slot.nonStriker),
          if (isAdmin)
            TextButton.icon(
              icon: const Icon(Icons.swap_vert),
              label: const Text('Swap strike'),
              onPressed: () => _edit((m) {
                final x = m.innings[i];
                final striker = x.strikerId;
                x.strikerId = x.nonStrikerId;
                x.nonStrikerId = striker;
              }),
            ),
          tile(
            'Bowler',
            innings.bowlerId == null || t.isRemoved(innings.bowlerId)
                ? 'Select bowler'
                : '${t.playerName(innings.bowlerId)}  '
                      '${bowler?.wickets ?? 0}/${bowler?.runs ?? 0} '
                      '(${bowler?.overs ?? '0.0'})',
            Slot.bowler,
          ),
          if (isAdmin)
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (final (choice, id) in [
                  ('team1', match.firstTeamId),
                  ('team2', match.secondTeamId),
                ])
                  TextButton.icon(
                    icon: const Icon(Icons.group, size: 18),
                    label: Text('${t.team(id).name} players'),
                    onPressed: () => _menu(choice),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _pad() {
    Widget button(String label, VoidCallback onTap, {Color? color}) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 60),
            padding: EdgeInsets.zero,
            backgroundColor: color ?? lineBlue,
            foregroundColor: color == null ? ink : Colors.white,
          ),
          onPressed: onTap,
          child: Text(label, style: const TextStyle(fontSize: 22)),
        ),
      ),
    );

    Widget run(int runs, {Color? color}) => button('$runs', () {
      if (_ready()) _ball(Ball(kind: _kind, runs: runs));
    }, color: color);

    return Column(
      children: [
        Wrap(
          spacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final kind in [
              BallKind.wide,
              BallKind.noBall,
              BallKind.bye,
              BallKind.legBye,
            ])
              ChoiceChip(
                label: Text(kindLabels[kind]!),
                selected: _kind == kind,
                selectedColor: const Color(0xFFFFD8A8),
                onSelected: (on) =>
                    setState(() => _kind = on ? kind : BallKind.run),
              ),
          ],
        ),
        if (_kind != BallKind.run)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${kindLabels[_kind]}: now tap the runs they ran (0 if none)',
              style: const TextStyle(color: warnOrange),
            ),
          ),
        Row(children: [run(0), run(1), run(2), run(3)]),
        Row(
          children: [
            run(4, color: const Color(0xFF00BFA5)),
            run(5),
            run(6, color: Colors.deepPurpleAccent),
            button('W', _wicket, color: Colors.redAccent),
          ],
        ),
      ],
    );
  }

  Widget _scorecardTab(Tournament t, CupMatch match) {
    Widget row(String name, List<String> cells, {String? note, Color? color}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: TextStyle(color: color)),
                    if (note != null)
                      Text(
                        note,
                        style: const TextStyle(color: inkSoft, fontSize: 12),
                      ),
                  ],
                ),
              ),
              for (final cell in cells)
                SizedBox(
                  width: 40,
                  child: Text(
                    cell,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: color),
                  ),
                ),
            ],
          ),
        );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (var i = 0; i < 2; i++)
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${t.team(match.battingTeamId(i)).name}  '
                    '${scoreOf(match, i).runs}/${scoreOf(match, i).wickets} '
                    '(${scoreOf(match, i).overs})',
                    style: const TextStyle(
                      color: gold,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Divider(),
                  row('Batter', ['R', 'B', '4s', '6s'], color: inkSoft),
                  for (final b in battingCard(t, match, i))
                    row(t.playerName(b.playerId), [
                      '${b.runs}',
                      '${b.balls}',
                      '${b.fours}',
                      '${b.sixes}',
                    ], note: b.howOut ?? 'not out'),
                  Text('Extras: ${scoreOf(match, i).extras}'),
                  const Divider(),
                  row('Bowler', ['O', 'R', 'W', 'Econ'], color: inkSoft),
                  for (final b in bowlingCard(match, i))
                    row(t.playerName(b.playerId), [
                      b.overs,
                      '${b.runs}',
                      '${b.wickets}',
                      b.economy.toStringAsFixed(1),
                    ]),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Changes one ball. [insert] adds a new ball before [index] instead.
  Future<void> _editBall(int i, int index, {bool insert = false}) async {
    final t = _t!;
    final match = _match!;
    final innings = match.innings[i];
    final Ball start;
    if (!insert) {
      start = innings.balls[index];
    } else {
      // A new ball starts with the same players as the one next to it.
      final near = innings.balls.isEmpty
          ? null
          : innings.balls[index.clamp(0, innings.balls.length - 1)];
      start = Ball(
        strikerId: near?.strikerId ?? innings.strikerId,
        nonStrikerId: near?.nonStrikerId ?? innings.nonStrikerId,
        bowlerId: near?.bowlerId ?? innings.bowlerId,
      );
    }
    final edit = await editBall(
      context,
      ball: start,
      // Players who left stay listed so their balls can still be fixed.
      batters: t.team(match.battingTeamId(i)).players,
      bowlers: t.team(match.bowlingTeamId(i)).players,
      canDelete: !insert,
    );
    if (edit == null || !mounted) return;
    _edit((m) {
      final balls = m.innings[i].balls;
      if (edit.delete) {
        balls.removeAt(index);
      } else if (insert) {
        balls.insert(index, edit.ball!);
      } else {
        balls[index] = edit.ball!;
      }
    });
  }

  Widget _ballsTab(Tournament t, CupMatch match, bool isAdmin) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (isAdmin)
          const Text(
            'Tap any ball to fix or delete it.',
            style: TextStyle(color: inkSoft),
          ),
        for (var i = 1; i >= 0; i--) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t.team(match.battingTeamId(i)).name,
                    style: const TextStyle(
                      color: gold,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (isAdmin && i <= currentInnings(t, match))
                  TextButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Add ball'),
                    onPressed: () => _editBall(
                      i,
                      _match!.innings[i].balls.length,
                      insert: true,
                    ),
                  ),
              ],
            ),
          ),
          for (final (over, balls) in oversOf(
            match.innings[i],
          ).indexed.toList().reversed)
            Card(
              child: Column(
                children: [
                  ListTile(
                    dense: true,
                    title: Text(
                      'Over ${over + 1}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  for (final index in balls.reversed)
                    _ballTile(t, match, i, index, isAdmin),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _ballTile(
    Tournament t,
    CupMatch match,
    int i,
    int index,
    bool isAdmin,
  ) {
    final ball = match.innings[i].balls[index];
    final who = ball.kind == BallKind.adjust
        ? 'Bonus / penalty runs'
        : '${t.playerName(ball.bowlerId)} to ${t.playerName(ball.strikerId)}';
    return ListTile(
      leading: _dot(ball),
      title: Text(who),
      subtitle: ball.wicket == null
          ? null
          : Text('${t.playerName(ball.outId)} out, ${ball.wicket!.label}'),
      onTap: isAdmin ? () => _editBall(i, index) : null,
      trailing: isAdmin
          ? IconButton(
              tooltip: 'Add a ball before this one',
              icon: const Icon(Icons.playlist_add),
              onPressed: () => _editBall(i, index, insert: true),
            )
          : null,
    );
  }
}

/// How the batter got out, runs completed first, and who is out.
class _WicketSheet extends StatefulWidget {
  final List<({String id, String name})> batters;

  const _WicketSheet({required this.batters});

  @override
  State<_WicketSheet> createState() => _WicketSheetState();
}

class _WicketSheetState extends State<_WicketSheet> {
  int _runs = 0;
  late String? _outId = widget.batters.firstOrNull?.id;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          NumberStepper(
            label: 'Runs completed',
            value: _runs,
            max: 10,
            onChanged: (v) => setState(() => _runs = v),
          ),
          if (widget.batters.length > 1) ...[
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Who is out?'),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final b in widget.batters)
                  ChoiceChip(
                    label: Text(b.name),
                    selected: _outId == b.id,
                    onSelected: (_) => setState(() => _outId = b.id),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          const Text(
            'Tap how they got out',
            style: TextStyle(color: gold, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final d in Dismissal.values)
                FilledButton.tonal(
                  onPressed: () => Navigator.pop(context, (d, _runs, _outId)),
                  child: Text(d.label),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
