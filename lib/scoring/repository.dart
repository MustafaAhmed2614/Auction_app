import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/firebase_providers.dart';
import 'models.dart';

abstract class ScoringRepository {
  Stream<List<Tournament>> watchTournaments();
  Stream<List<CupMatch>> watchMatches(String tournamentId);
  Future<void> saveTournament(Tournament tournament);
  Future<void> deleteTournament(String tournamentId);
  Future<void> saveMatch(String tournamentId, CupMatch match);
  Future<void> deleteMatch(String tournamentId, String matchId);
}

class FirestoreScoringRepository implements ScoringRepository {
  final FirebaseFirestore _firestore;

  FirestoreScoringRepository(this._firestore);

  CollectionReference<Map<String, dynamic>> get _tournaments =>
      _firestore.collection('cup_tournaments');

  CollectionReference<Map<String, dynamic>> _matches(String tournamentId) =>
      _tournaments.doc(tournamentId).collection('matches');

  @override
  Stream<List<Tournament>> watchTournaments() => _tournaments.snapshots().map(
    (snapshot) =>
        snapshot.docs.map((d) => Tournament.fromJson(d.data())).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
  );

  @override
  Stream<List<CupMatch>> watchMatches(String tournamentId) =>
      _matches(tournamentId).snapshots().map(
        (snapshot) =>
            snapshot.docs.map((d) => CupMatch.fromJson(d.data())).toList()
              ..sort((a, b) => a.number.compareTo(b.number)),
      );

  @override
  Future<void> saveTournament(Tournament tournament) =>
      _tournaments.doc(tournament.id).set(tournament.toJson());

  @override
  Future<void> deleteTournament(String tournamentId) async {
    final matches = await _matches(tournamentId).get();
    final batch = _firestore.batch();
    for (final doc in matches.docs) {
      batch.delete(doc.reference);
    }
    batch.delete(_tournaments.doc(tournamentId));
    await batch.commit();
  }

  @override
  Future<void> saveMatch(String tournamentId, CupMatch match) =>
      _matches(tournamentId).doc(match.id).set(match.toJson());

  @override
  Future<void> deleteMatch(String tournamentId, String matchId) =>
      _matches(tournamentId).doc(matchId).delete();
}

final scoringRepositoryProvider = Provider<ScoringRepository>(
  (ref) => FirestoreScoringRepository(ref.watch(firestoreProvider)),
);

final tournamentsProvider = StreamProvider<List<Tournament>>(
  (ref) => ref.watch(scoringRepositoryProvider).watchTournaments(),
);

final cupMatchesProvider = StreamProvider.family<List<CupMatch>, String>(
  (ref, id) => ref.watch(scoringRepositoryProvider).watchMatches(id),
);

/// Runs a write without waiting for the server, so scoring carries on with a
/// bad connection, and shows a message if the write is refused.
void save(BuildContext context, Future<void> write) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  write.catchError((Object error) {
    messenger?.showSnackBar(SnackBar(content: Text(saveError(error))));
  });
}

String saveError(Object error) =>
    error is FirebaseException && error.code == 'permission-denied'
    ? 'Not allowed. Publish the new Firestore rules and sign in as admin.'
    : 'Could not save: $error';
