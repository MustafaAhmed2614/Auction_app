import 'package:bpl_auction/providers/auth_provider.dart';
import 'package:bpl_auction/scoring/engine.dart';
import 'package:bpl_auction/scoring/repository.dart';
import 'package:bpl_auction/scoring/screens/tournaments_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_repository.dart';

void main() {
  testWidgets('create a cup, teams and a match, then score and undo', (
    tester,
  ) async {
    // A small phone, so anything that overflows fails the test.
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = FakeScoringRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          scoringRepositoryProvider.overrideWithValue(repo),
          isAdminProvider.overrideWithValue(true),
        ],
        child: MaterialApp(
          theme: ThemeData(brightness: Brightness.dark),
          home: const TournamentsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder.first);
      await tester.pumpAndSettle();
      await tester.tap(finder.first);
      await tester.pumpAndSettle();
    }

    Future<void> type(String text) async {
      await tester.enterText(find.byType(TextField).last, text);
      await tap(find.text('Save'));
    }

    await tap(find.text('New tournament'));
    await type('Apartment Cup');

    await tap(find.text('Teams'));
    for (final (team, players) in [
      ('Block A', 'Ali, Sam, Raj'),
      ('Block B', 'Zed\nOmar\nJay'),
    ]) {
      await tap(find.text('Add team'));
      await type(team);
      await tap(find.text('Add players'));
      await type(players);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    await tap(find.text('Matches'));
    await tap(find.text('New match'));
    await tap(find.text('SAVE'));
    await tap(find.text('Match 1 · 6 overs'));

    final tournament = repo.tournaments.values.single;
    saved() => repo.matches[tournament.id]!.values.single;

    Future<void> choose(String slot, String name) async {
      await tap(find.text(slot));
      await tap(find.widgetWithText(ListTile, name));
    }

    // The toss comes first: no run buttons until it is done.
    expect(find.widgetWithText(FilledButton, '4'), findsNothing);
    await tap(find.widgetWithText(ChoiceChip, 'Block B'));
    await tap(find.text('Bowl first'));
    expect(saved().firstTeamId, tournament.teams[0].id);
    expect(find.text('Block B won the toss and chose to bowl'), findsOneWidget);

    // Tapping a run first asks for the players instead of scoring.
    await tap(find.widgetWithText(FilledButton, '4'));
    expect(find.text('Who is batting?'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(saved().innings[0].balls, isEmpty);

    await choose('Select batter', 'Ali');
    await choose('Select batter', 'Sam');
    await choose('Select bowler', 'Zed');

    await tap(find.widgetWithText(FilledButton, '4'));
    await tap(find.text('Wide'));
    await tap(find.widgetWithText(FilledButton, '0'));
    expect(scoreOf(saved(), 0).runs, 5);
    expect(scoreOf(saved(), 0).balls, 1);

    await tap(find.text('Undo'));
    expect(scoreOf(saved(), 0).runs, 4);

    await tap(find.widgetWithText(FilledButton, 'W'));
    await tap(find.widgetWithText(FilledButton, 'Bowled'));
    expect(scoreOf(saved(), 0).wickets, 1);

    // A new player joins in the middle of the match.
    await tap(find.text('Select batter'));
    await tester.enterText(find.byType(TextField).last, 'Newbie');
    await tap(find.byTooltip('Add player'));
    expect(repo.tournaments.values.single.teams[0].players.length, 4);
    expect(find.textContaining('Newbie'), findsOneWidget);

    // Cut the overs during the match.
    await tap(find.byTooltip('Match settings and overs'));
    await tap(find.byTooltip('Less 1st innings overs'));
    await tap(find.text('SAVE'));
    expect(saved().innings[0].overs, 5);

    // Fix an earlier ball.
    await tap(find.text('Balls'));
    await tap(find.text('Zed to Ali').last);
    await tap(find.byTooltip('More Runs'));
    await tap(find.widgetWithText(FilledButton, 'Save'));
    expect(scoreOf(saved(), 0).runs, 5);

    // Remove a player who has already batted, from inside the match.
    await tap(find.text('Score'));
    await tap(find.text('Block A players'));
    await tap(find.byTooltip('Remove Ali'));
    await tap(find.widgetWithText(FilledButton, 'Remove'));
    expect(find.text('Bring back'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(find.text('Scorecard'));
    expect(find.text('Ali'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
