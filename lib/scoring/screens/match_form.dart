import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../engine.dart';
import '../models.dart';
import 'common.dart';

/// Creates a match, or edits [match]. Returns null if cancelled.
Future<CupMatch?> showMatchForm(
  BuildContext context,
  Tournament t, {
  CupMatch? match,
  int number = 1,
}) => Navigator.push<CupMatch>(
  context,
  MaterialPageRoute(
    builder: (_) => _MatchForm(t, match, number),
    fullscreenDialog: true,
  ),
);

class _MatchForm extends StatefulWidget {
  final Tournament t;
  final CupMatch? match;
  final int number;

  const _MatchForm(this.t, this.match, this.number);

  @override
  State<_MatchForm> createState() => _MatchFormState();
}

class _MatchFormState extends State<_MatchForm> {
  late final CupMatch draft =
      widget.match?.clone() ??
      CupMatch(
        id: const Uuid().v4(),
        number: widget.number,
        firstTeamId: widget.t.teams[0].id,
        secondTeamId: widget.t.teams[1].id,
        overs: widget.t.overs,
      );
  late final _title = TextEditingController(text: draft.title);
  late final _target = TextEditingController(
    text: draft.target?.toString() ?? '',
  );

  bool get _editing => widget.match != null;
  bool get _started => draft.hasStarted;

  @override
  void dispose() {
    _title.dispose();
    _target.dispose();
    super.dispose();
  }

  void _done() {
    if (draft.firstTeamId == draft.secondTeamId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick two different teams.')),
      );
      return;
    }
    draft.title = _title.text.trim();
    final target = int.tryParse(_target.text.trim());
    draft.target = target != null && target > 0 ? target : null;
    Navigator.pop(context, draft);
  }

  Widget _teamPicker(
    String label,
    String value,
    ValueChanged<String> onChanged,
  ) => DropdownButtonFormField<String>(
    key: ValueKey('$label$value'),
    initialValue: value,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final team in widget.t.teams)
        DropdownMenuItem(value: team.id, child: Text(team.name)),
    ],
    onChanged: _started ? null : (v) => setState(() => onChanged(v!)),
  );

  @override
  Widget build(BuildContext context) {
    final sameOvers = !_started;
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Match settings' : 'New match'),
        actions: [TextButton(onPressed: _done, child: const Text('SAVE'))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            decoration: const InputDecoration(
              labelText: 'Name (optional)',
              hintText: 'Final',
            ),
          ),
          _teamPicker(
            'Bats first',
            draft.firstTeamId,
            (v) => draft.firstTeamId = v,
          ),
          _teamPicker(
            'Bats second',
            draft.secondTeamId,
            (v) => draft.secondTeamId = v,
          ),
          if (!_started)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.swap_vert),
                label: const Text('Swap batting order'),
                onPressed: () => setState(() {
                  final first = draft.firstTeamId;
                  draft.firstTeamId = draft.secondTeamId;
                  draft.secondTeamId = first;
                }),
              ),
            ),
          const SizedBox(height: 8),
          NumberStepper(
            label: sameOvers ? 'Overs' : '1st innings overs',
            value: draft.innings[0].overs,
            min: 1,
            max: 50,
            onChanged: (v) => setState(() {
              draft.innings[0].overs = v;
              if (sameOvers) draft.innings[1].overs = v;
            }),
          ),
          if (!sameOvers)
            NumberStepper(
              label: '2nd innings overs',
              value: draft.innings[1].overs,
              min: 1,
              max: 50,
              onChanged: (v) => setState(() => draft.innings[1].overs = v),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Set wickets by hand'),
            subtitle: const Text('Off: based on the number of players'),
            value: draft.wickets != null,
            onChanged: (on) => setState(
              () => draft.wickets = on ? wicketLimit(widget.t, draft, 0) : null,
            ),
          ),
          if (draft.wickets != null)
            NumberStepper(
              label: 'Wickets per innings',
              value: draft.wickets!,
              min: 1,
              max: 30,
              onChanged: (v) => setState(() => draft.wickets = v),
            )
          else
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Last player bats alone'),
              value: draft.lastManBats,
              onChanged: (v) => setState(() => draft.lastManBats = v),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Wide / no-ball gives 1 run'),
            value: draft.extraRun == 1,
            onChanged: (v) => setState(() => draft.extraRun = v ? 1 : 0),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Counts for the points table'),
            subtitle: const Text('Turn off for a final or friendly'),
            value: draft.countsForTable,
            onChanged: (v) => setState(() => draft.countsForTable = v),
          ),
          if (_editing)
            TextField(
              controller: _target,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Target for 2nd innings (optional)',
                helperText: 'Leave empty to use 1st innings score + 1',
              ),
            ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _done, child: const Text('Save match')),
        ],
      ),
    );
  }
}
