import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../providers/auth_provider.dart';
import '../engine.dart';
import '../models.dart';
import '../repository.dart';
import 'common.dart';
import 'match_form.dart';
import 'scoring_screen.dart';
import 'team_screen.dart';
import '../../theme.dart';

class TournamentScreen extends ConsumerWidget {
  final String tournamentId;

  const TournamentScreen({super.key, required this.tournamentId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider);
    final tournament = ref
        .watch(tournamentsProvider)
        .value
        ?.where((t) => t.id == tournamentId)
        .firstOrNull;
    final matches = ref.watch(cupMatchesProvider(tournamentId));

    if (tournament == null) {
      return const CupScaffold(
        title: 'Tournament',
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return DefaultTabController(
      length: 4,
      child: CupScaffold(
        title: tournament.name,
        actions: [if (isAdmin) _menu(context, ref, tournament)],
        bottom: const TabBar(
          indicatorColor: gold,
          labelColor: gold,
          tabs: [
            Tab(text: 'Matches'),
            Tab(text: 'Teams'),
            Tab(text: 'Table'),
            Tab(text: 'Stats'),
          ],
        ),
        body: matches.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => EmptyHint(saveError(error)),
          data: (list) => TabBarView(
            children: [
              _MatchesTab(tournament, list, isAdmin),
              _TeamsTab(tournament, list, isAdmin),
              _TableTab(tournament, list),
              _StatsTab(tournament, list),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menu(BuildContext context, WidgetRef ref, Tournament t) {
    final repo = ref.read(scoringRepositoryProvider);
    return PopupMenuButton<String>(
      onSelected: (choice) async {
        if (choice == 'rename') {
          final name = await askText(
            context,
            'Rename tournament',
            initial: t.name,
          );
          if (name == null || !context.mounted) return;
          save(context, repo.saveTournament(t.clone()..name = name));
        } else {
          final yes = await confirm(
            context,
            'Delete ${t.name}?',
            'All its teams, matches and scores will be gone for good.',
          );
          if (!yes || !context.mounted) return;
          save(context, repo.deleteTournament(t.id));
          Navigator.pop(context);
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'rename', child: Text('Rename tournament')),
        PopupMenuItem(value: 'delete', child: Text('Delete tournament')),
      ],
    );
  }
}

class _MatchesTab extends ConsumerWidget {
  final Tournament t;
  final List<CupMatch> matches;
  final bool isAdmin;

  const _MatchesTab(this.t, this.matches, this.isAdmin);

  int get _nextNumber =>
      matches.fold(0, (n, m) => m.number > n ? m.number : n) + 1;

  void _open(BuildContext context, CupMatch match) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ScoringScreen(tournamentId: t.id, matchId: match.id),
    ),
  );

  Future<void> _newMatch(BuildContext context, WidgetRef ref) async {
    final match = await showMatchForm(context, t, number: _nextNumber);
    if (match == null || !context.mounted) return;
    save(context, ref.read(scoringRepositoryProvider).saveMatch(t.id, match));
  }

  void _allPlayAll(BuildContext context, WidgetRef ref) {
    final repo = ref.read(scoringRepositoryProvider);
    var number = _nextNumber;
    for (final (a, b) in roundRobin(t.teams)) {
      final exists = matches.any(
        (m) =>
            m.countsForTable &&
            {m.firstTeamId, m.secondTeamId}.containsAll([a, b]),
      );
      if (exists) continue;
      save(
        context,
        repo.saveMatch(
          t.id,
          CupMatch(
            id: const Uuid().v4(),
            number: number++,
            firstTeamId: a,
            secondTeamId: b,
            overs: t.overs,
          ),
        ),
      );
    }
    if (number == _nextNumber) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Every pair already has a match.')),
      );
    }
  }

  String _line(CupMatch m, String teamId) {
    final i = m.firstTeamId == teamId ? 0 : 1;
    final innings = m.innings[i];
    if (innings.balls.isEmpty) return '';
    final score = scoreOf(m, i);
    return '${score.runs}/${score.wickets} (${score.overs})';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = t.teams.length >= 2;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (isAdmin && !ready)
          const EmptyHint('Add at least two teams in the Teams tab first.'),
        if (isAdmin && ready) ...[
          FilledButton.icon(
            onPressed: () => _newMatch(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('New match'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _allPlayAll(context, ref),
            icon: const Icon(Icons.autorenew),
            label: const Text('Make all-play-all fixtures'),
          ),
          const SizedBox(height: 8),
        ],
        if (matches.isEmpty && !isAdmin) const EmptyHint('No matches yet.'),
        for (final m in matches)
          Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _open(context, m),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${m.label} · ${m.innings[0].overs} overs',
                      style: const TextStyle(color: gold, fontSize: 12),
                    ),
                    for (final id in [m.firstTeamId, m.secondTeamId])
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                t.team(id).name,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Text(_line(m, id)),
                          ],
                        ),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      matchComplete(t, m)
                          ? resultText(t, m)
                          : m.hasStarted
                          ? 'In progress'
                          : 'Not started',
                      style: const TextStyle(color: winGreen),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _TeamsTab extends ConsumerWidget {
  final Tournament t;
  final List<CupMatch> matches;
  final bool isAdmin;

  const _TeamsTab(this.t, this.matches, this.isAdmin);

  Future<void> _addTeam(BuildContext context, WidgetRef ref) async {
    final name = await askText(context, 'New team', hint: 'Block A');
    if (name == null || !context.mounted) return;
    final team = CupTeam(id: const Uuid().v4(), name: name);
    save(
      context,
      ref
          .read(scoringRepositoryProvider)
          .saveTournament(t.clone()..teams.add(team)),
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TeamScreen(tournamentId: t.id, teamId: team.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (isAdmin) ...[
          FilledButton.icon(
            onPressed: () => _addTeam(context, ref),
            icon: const Icon(Icons.group_add),
            label: const Text('Add team'),
          ),
          const SizedBox(height: 8),
          NumberStepper(
            label: 'Overs for new matches',
            value: t.overs,
            min: 1,
            max: 50,
            onChanged: (v) => save(
              context,
              ref
                  .read(scoringRepositoryProvider)
                  .saveTournament(t.clone()..overs = v),
            ),
          ),
        ],
        for (final team in t.teams)
          Card(
            child: ListTile(
              title: Text(team.name),
              subtitle: Text(
                team.activePlayers.isEmpty
                    ? 'No players yet'
                    : team.activePlayers.map((p) => p.name).join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      TeamScreen(tournamentId: t.id, teamId: team.id),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _TableTab extends StatelessWidget {
  final Tournament t;
  final List<CupMatch> matches;

  const _TableTab(this.t, this.matches);

  @override
  Widget build(BuildContext context) {
    final rows = pointsTable(t, matches);
    if (rows.isEmpty) return const EmptyHint('Add teams to see the table.');
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        _row('Team', ['P', 'W', 'L', 'T', 'Pts', 'NRR'], header: true),
        for (final r in rows)
          _row(r.team.name, [
            '${r.played}',
            '${r.won}',
            '${r.lost}',
            '${r.tied}',
            '${r.points}',
            r.netRunRate.toStringAsFixed(2),
          ]),
      ],
    );
  }

  Widget _row(String name, List<String> cells, {bool header = false}) {
    final style = TextStyle(
      fontWeight: header ? FontWeight.bold : FontWeight.normal,
      color: header ? gold : ink,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(name, style: style, overflow: TextOverflow.ellipsis),
          ),
          for (var i = 0; i < cells.length; i++)
            SizedBox(
              width: i == cells.length - 1 ? 52 : 32,
              child: Text(cells[i], textAlign: TextAlign.center, style: style),
            ),
        ],
      ),
    );
  }
}

class _StatsTab extends StatelessWidget {
  final Tournament t;
  final List<CupMatch> matches;

  const _StatsTab(this.t, this.matches);

  @override
  Widget build(BuildContext context) {
    final stats = tournamentStats(t, matches);
    final batters = stats.batting.where((b) => b.balls > 0).take(10).toList();
    final bowlers = stats.bowling.take(10).toList();
    if (batters.isEmpty && bowlers.isEmpty) {
      return const EmptyHint(
        'Pick batters and bowlers while scoring to see stats here.',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _title('Most runs'),
        for (final b in batters)
          _row(
            t.playerName(b.playerId),
            '${b.balls} balls · ${b.fours}x4 · ${b.sixes}x6',
            '${b.runs}',
          ),
        const SizedBox(height: 16),
        _title('Most wickets'),
        for (final b in bowlers)
          _row(
            t.playerName(b.playerId),
            '${b.overs} overs · ${b.runs} runs',
            '${b.wickets}',
          ),
      ],
    );
  }

  Widget _title(String text) => Text(
    text,
    style: const TextStyle(
      color: gold,
      fontSize: 18,
      fontWeight: FontWeight.bold,
    ),
  );

  Widget _row(String name, String detail, String value) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    title: Text(name),
    subtitle: Text(detail),
    trailing: Text(value, style: const TextStyle(fontSize: 20)),
  );
}
