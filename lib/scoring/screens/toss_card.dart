import 'dart:math';

import 'package:flutter/material.dart';

import '../models.dart';
import 'common.dart';

/// Who won the toss, and whether they bat or bowl first.
class TossCard extends StatefulWidget {
  final List<CupTeam> teams;
  final void Function(String winnerId, bool bats) onDone;

  const TossCard({super.key, required this.teams, required this.onDone});

  @override
  State<TossCard> createState() => _TossCardState();
}

class _TossCardState extends State<TossCard> {
  String? _winner;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Toss',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: gold,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text('Who won the toss?', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final team in widget.teams)
                  ChoiceChip(
                    label: Text(team.name),
                    selected: _winner == team.id,
                    onSelected: (_) => setState(() => _winner = team.id),
                  ),
              ],
            ),
            TextButton.icon(
              icon: const Icon(Icons.casino),
              label: const Text('Flip a coin for us'),
              onPressed: () => setState(
                () => _winner = widget.teams[Random().nextInt(2)].id,
              ),
            ),
            if (_winner != null) ...[
              const Text('What did they choose?', textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.sports_cricket),
                      label: const Text('Bat first'),
                      onPressed: () => widget.onDone(_winner!, true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.sports_baseball),
                      label: const Text('Bowl first'),
                      onPressed: () => widget.onDone(_winner!, false),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
