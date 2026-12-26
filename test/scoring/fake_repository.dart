import 'dart:async';

import 'package:bpl_auction/scoring/models.dart';
import 'package:bpl_auction/scoring/repository.dart';

/// Keeps everything in memory, behaving like the database streams.
class FakeScoringRepository implements ScoringRepository {
  final tournaments = <String, Tournament>{};
  final matches = <String, Map<String, CupMatch>>{};
  final _changed = StreamController<void>.broadcast();

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changed.stream.map((_) => read());
  }

  @override
  Stream<List<Tournament>> watchTournaments() =>
      _watch(() => [for (final t in tournaments.values) t.clone()]);

  @override
  Stream<List<CupMatch>> watchMatches(String id) => _watch(
    () =>
        [for (final m in matches[id]?.values ?? <CupMatch>[]) m.clone()]
          ..sort((a, b) => a.number.compareTo(b.number)),
  );

  @override
  Future<void> saveTournament(Tournament t) async {
    tournaments[t.id] = t.clone();
    _changed.add(null);
  }

  @override
  Future<void> deleteTournament(String id) async {
    tournaments.remove(id);
    matches.remove(id);
    _changed.add(null);
  }

  @override
  Future<void> saveMatch(String id, CupMatch m) async {
    (matches[id] ??= {})[m.id] = m.clone();
    _changed.add(null);
  }

  @override
  Future<void> deleteMatch(String id, String matchId) async {
    matches[id]?.remove(matchId);
    _changed.add(null);
  }
}
