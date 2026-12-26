import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../providers/auth_provider.dart';
import '../engine.dart';
import '../models.dart';
import '../repository.dart';
import 'common.dart';

/// Edit one team's name and players.
class TeamScreen extends ConsumerWidget {
  final String tournamentId;
  final String teamId;

  const TeamScreen({
    super.key,
    required this.tournamentId,
    required this.teamId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider);
    final t = ref
        .watch(tournamentsProvider)
        .value
        ?.where((t) => t.id == tournamentId)
        .firstOrNull;
    final matches = ref.watch(cupMatchesProvider(tournamentId)).value;
    final team = t?.teams.where((x) => x.id == teamId).firstOrNull;

    if (t == null || team == null || matches == null) {
      return const CupScaffold(
        title: 'Team',
        body: Center(child: CircularProgressIndicator()),
      );
    }

    void change(void Function(CupTeam team) edit) {
      final next = t.clone();
      edit(next.teams.firstWhere((x) => x.id == teamId));
      save(context, ref.read(scoringRepositoryProvider).saveTournament(next));
    }

    void refuse(String message) => ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));

    return CupScaffold(
      title: team.name,
      actions: [
        if (isAdmin)
          IconButton(
            tooltip: 'Rename team',
            icon: const Icon(Icons.edit),
            onPressed: () async {
              final name = await askText(
                context,
                'Rename team',
                initial: team.name,
              );
              if (name != null) change((x) => x.name = name);
            },
          ),
        if (isAdmin)
          IconButton(
            tooltip: 'Delete team',
            icon: const Icon(Icons.delete),
            onPressed: () async {
              final used = matches.any(
                (m) => m.firstTeamId == teamId || m.secondTeamId == teamId,
              );
              if (used) {
                refuse('Delete this team\'s matches first.');
                return;
              }
              final yes = await confirm(
                context,
                'Delete ${team.name}?',
                'The team and its players will be removed.',
              );
              if (!yes || !context.mounted) return;
              final next = t.clone()..teams.removeWhere((x) => x.id == teamId);
              save(
                context,
                ref.read(scoringRepositoryProvider).saveTournament(next),
              );
              Navigator.pop(context);
            },
          ),
      ],
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.person_add),
              label: const Text('Add players'),
              onPressed: () async {
                final text = await askText(
                  context,
                  'Add players',
                  hint: 'One name per line, or separated by commas',
                  multiline: true,
                );
                if (text == null) return;
                change(
                  (x) => x.players.addAll([
                    for (final name in splitNames(text))
                      CupPlayer(id: const Uuid().v4(), name: name),
                  ]),
                );
              },
            )
          : null,
      body: team.players.isEmpty
          ? const EmptyHint('No players yet.')
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                for (final (index, player) in team.activePlayers.indexed)
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(child: Text('${index + 1}')),
                      title: Text(player.name),
                      onTap: !isAdmin
                          ? null
                          : () async {
                              final name = await askText(
                                context,
                                'Rename player',
                                initial: player.name,
                              );
                              if (name == null) return;
                              change(
                                (x) =>
                                    x.players
                                            .firstWhere(
                                              (p) => p.id == player.id,
                                            )
                                            .name =
                                        name,
                              );
                            },
                      trailing: !isAdmin
                          ? null
                          : IconButton(
                              tooltip: 'Remove ${player.name}',
                              icon: const Icon(Icons.close),
                              onPressed: () async {
                                final used = playerUsed(player.id, matches);
                                final yes = await confirm(
                                  context,
                                  'Remove ${player.name}?',
                                  used
                                      ? 'Their runs and wickets stay on the '
                                            'scorecards. You can bring them back.'
                                      : 'They have not played yet.',
                                  action: 'Remove',
                                );
                                if (!yes || !context.mounted) return;
                                change((x) {
                                  if (used) {
                                    x.players
                                            .firstWhere(
                                              (p) => p.id == player.id,
                                            )
                                            .removed =
                                        true;
                                  } else {
                                    x.players.removeWhere(
                                      (p) => p.id == player.id,
                                    );
                                  }
                                });
                              },
                            ),
                    ),
                  ),
                if (team.players.any((p) => p.removed)) ...[
                  const Padding(
                    padding: EdgeInsets.only(top: 16, bottom: 4),
                    child: Text('Removed', style: TextStyle(color: gold)),
                  ),
                  for (final player in team.players.where((p) => p.removed))
                    Card(
                      child: ListTile(
                        title: Text(player.name),
                        trailing: !isAdmin
                            ? null
                            : TextButton(
                                onPressed: () => change(
                                  (x) =>
                                      x.players
                                              .firstWhere(
                                                (p) => p.id == player.id,
                                              )
                                              .removed =
                                          false,
                                ),
                                child: const Text('Bring back'),
                              ),
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}
