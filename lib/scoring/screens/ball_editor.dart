import 'package:flutter/material.dart';

import '../models.dart';
import 'common.dart';
import '../../theme.dart';

/// What the editor returns: the changed ball, or delete it.
typedef BallEdit = ({Ball? ball, bool delete});

Future<BallEdit?> editBall(
  BuildContext context, {
  required Ball ball,
  required List<CupPlayer> batters,
  required List<CupPlayer> bowlers,
  required bool canDelete,
}) => showModalBottomSheet<BallEdit>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _BallEditor(ball.clone(), batters, bowlers, canDelete),
);

const kindLabels = {
  BallKind.run: 'Normal',
  BallKind.wide: 'Wide',
  BallKind.noBall: 'No ball',
  BallKind.bye: 'Bye',
  BallKind.legBye: 'Leg bye',
  BallKind.adjust: 'Bonus / penalty',
};

class _BallEditor extends StatefulWidget {
  final Ball ball;
  final List<CupPlayer> batters;
  final List<CupPlayer> bowlers;
  final bool canDelete;

  const _BallEditor(this.ball, this.batters, this.bowlers, this.canDelete);

  @override
  State<_BallEditor> createState() => _BallEditorState();
}

class _BallEditorState extends State<_BallEditor> {
  Ball get ball => widget.ball;

  Widget _player(
    String label,
    String? value,
    List<CupPlayer> players,
    ValueChanged<String?> onChanged,
  ) => DropdownButtonFormField<String?>(
    initialValue: players.any((p) => p.id == value) ? value : null,
    decoration: InputDecoration(labelText: label),
    items: [
      const DropdownMenuItem(value: null, child: Text('—')),
      for (final p in players)
        DropdownMenuItem(value: p.id, child: Text(p.name)),
    ],
    onChanged: (v) => setState(() => onChanged(v)),
  );

  @override
  Widget build(BuildContext context) {
    final adjust = ball.kind == BallKind.adjust;
    final complete =
        adjust || (ball.strikerId != null && ball.bowlerId != null);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final kind in BallKind.values)
                  ChoiceChip(
                    label: Text(kindLabels[kind]!),
                    selected: ball.kind == kind,
                    onSelected: (_) => setState(() {
                      ball.kind = kind;
                      if (kind == BallKind.adjust) ball.wicket = null;
                      if (kind != BallKind.adjust && ball.runs < 0) {
                        ball.runs = 0;
                      }
                    }),
                  ),
              ],
            ),
            NumberStepper(
              label: ball.isWideOrNoBall ? 'Extra runs run' : 'Runs',
              value: ball.runs,
              min: adjust ? -50 : 0,
              max: 50,
              onChanged: (v) => setState(() => ball.runs = v),
            ),
            if (!adjust) ...[
              DropdownButtonFormField<Dismissal?>(
                initialValue: ball.wicket,
                decoration: const InputDecoration(labelText: 'Wicket'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('No wicket')),
                  for (final d in Dismissal.values)
                    DropdownMenuItem(value: d, child: Text(d.label)),
                ],
                onChanged: (v) => setState(() {
                  ball.wicket = v;
                  ball.outId = v == null ? null : ball.outId ?? ball.strikerId;
                }),
              ),
              _player('Batter', ball.strikerId, widget.batters, (v) {
                if (ball.outId == ball.strikerId) ball.outId = v;
                ball.strikerId = v;
              }),
              _player(
                'Other batter',
                ball.nonStrikerId,
                widget.batters,
                (v) => ball.nonStrikerId = v,
              ),
              if (ball.wicket != null)
                _player(
                  'Who is out',
                  ball.outId,
                  widget.batters,
                  (v) => ball.outId = v,
                ),
              _player(
                'Bowler',
                ball.bowlerId,
                widget.bowlers,
                (v) => ball.bowlerId = v,
              ),
            ],
            const SizedBox(height: 16),
            if (!complete)
              const Text(
                'Select the batter and bowler to save',
                style: TextStyle(color: warnOrange),
              ),
            Row(
              children: [
                if (widget.canDelete)
                  TextButton.icon(
                    icon: const Icon(Icons.delete),
                    label: const Text('Delete ball'),
                    onPressed: () =>
                        Navigator.pop(context, (ball: null, delete: true)),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: !complete
                      ? null
                      : () =>
                            Navigator.pop(context, (ball: ball, delete: false)),
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
