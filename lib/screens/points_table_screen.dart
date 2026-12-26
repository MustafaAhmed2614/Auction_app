import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/points_table_provider.dart';
import '../theme.dart';

class PointsTableScreen extends ConsumerWidget {
  const PointsTableScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final standings = ref.watch(pointsTableProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('BPL Points Table'),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [pageTop, pageBottom],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Column(
          children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
              child: const Row(
                children: [
                  Expanded(flex: 3, child: Text('Team', style: TextStyle(color: ink, fontWeight: FontWeight.bold))),
                  Expanded(flex: 1, child: Text('M', textAlign: TextAlign.center, style: TextStyle(color: ink, fontWeight: FontWeight.bold))),
                  Expanded(flex: 1, child: Text('W', textAlign: TextAlign.center, style: TextStyle(color: ink, fontWeight: FontWeight.bold))),
                  Expanded(flex: 1, child: Text('L', textAlign: TextAlign.center, style: TextStyle(color: ink, fontWeight: FontWeight.bold))),
                  Expanded(flex: 1, child: Text('Pt', textAlign: TextAlign.center, style: TextStyle(color: accent, fontWeight: FontWeight.bold))),
                  Expanded(flex: 2, child: Text('NRR', textAlign: TextAlign.center, style: TextStyle(color: ink, fontWeight: FontWeight.bold))),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: standings.length,
                itemBuilder: (context, index) {
                  final stat = standings[index];
                  final isTopTwo = index < 2; // Finalists
                  return Container(
                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
                    decoration: BoxDecoration(
                      color: isTopTwo ? accent.withValues(alpha: 0.2) : Colors.transparent,
                      border: const Border(bottom: BorderSide(color: Colors.white)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3, 
                          child: Row(
                            children: [
                              Text('${index + 1}. ', style: const TextStyle(color: inkSoft, fontWeight: FontWeight.bold)),
                              Expanded(child: Text(stat.team.name, style: const TextStyle(color: ink, fontWeight: FontWeight.bold, overflow: TextOverflow.ellipsis))),
                            ]
                          )
                        ),
                        Expanded(flex: 1, child: Text('${stat.matchesPlayed}', textAlign: TextAlign.center, style: const TextStyle(color: inkSoft))),
                        Expanded(flex: 1, child: Text('${stat.won}', textAlign: TextAlign.center, style: const TextStyle(color: winGreen))),
                        Expanded(flex: 1, child: Text('${stat.lost}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent))),
                        Expanded(flex: 1, child: Text('${stat.points}', textAlign: TextAlign.center, style: const TextStyle(color: accent, fontWeight: FontWeight.bold, fontSize: 16))),
                        Expanded(flex: 2, child: Text(stat.nrr.toStringAsFixed(3), textAlign: TextAlign.center, style: const TextStyle(color: ink))),
                      ],
                    ),
                  );
                },
              ),
            ),
            Container(
               padding: const EdgeInsets.all(16),
               color: Colors.white,
               child: const Text('Top 2 teams qualify for the Final.', style: TextStyle(color: inkSoft, fontStyle: FontStyle.italic)),
            )
          ],
        ),
      ),
    );
  }
}
