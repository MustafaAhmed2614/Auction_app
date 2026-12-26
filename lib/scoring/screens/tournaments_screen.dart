import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../providers/auth_provider.dart';
import '../models.dart';
import '../repository.dart';
import 'common.dart';
import 'tournament_screen.dart';

class TournamentsScreen extends ConsumerWidget {
  const TournamentsScreen({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final name = await askText(
      context,
      'New tournament',
      hint: 'Apartment Cup',
    );
    if (name == null || !context.mounted) return;
    final tournament = Tournament(
      id: const Uuid().v4(),
      name: name,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    save(
      context,
      ref.read(scoringRepositoryProvider).saveTournament(tournament),
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TournamentScreen(tournamentId: tournament.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider);
    final tournaments = ref.watch(tournamentsProvider);

    return CupScaffold(
      title: 'Cricket Scoring',
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _create(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('New tournament'),
            )
          : null,
      body: tournaments.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyHint(saveError(error)),
        data: (list) => list.isEmpty
            ? EmptyHint(
                isAdmin
                    ? 'No tournaments yet.\nTap "New tournament" to start.'
                    : 'No tournaments yet.',
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  for (final t in list)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.emoji_events, color: gold),
                        title: Text(t.name),
                        subtitle: Text(
                          '${t.teams.length} teams · ${t.overs} overs',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                TournamentScreen(tournamentId: t.id),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
