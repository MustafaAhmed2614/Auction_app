import 'package:flutter/material.dart';

import '../models.dart';
import 'common.dart';

/// What was chosen: an existing player id or a new player's name.
typedef PlayerChoice = ({String? id, String? newName});

/// Bottom sheet to pick a player, type a new one, or clear the choice.
Future<PlayerChoice?> pickPlayer(
  BuildContext context, {
  required String title,
  required List<CupPlayer> players,
  String? selected,
}) => showModalBottomSheet<PlayerChoice>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _Picker(title, players, selected),
);

class _Picker extends StatefulWidget {
  final String title;
  final List<CupPlayer> players;
  final String? selected;

  const _Picker(this.title, this.players, this.selected);

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _addNew() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(context, (id: null, newName: name));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(
              widget.title,
              style: const TextStyle(
                color: gold,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'New player',
                suffixIcon: IconButton(
                  tooltip: 'Add player',
                  icon: const Icon(Icons.person_add),
                  onPressed: _addNew,
                ),
              ),
              onSubmitted: (_) => _addNew(),
            ),
            for (final player in widget.players)
              ListTile(
                title: Text(player.name),
                trailing: player.id == widget.selected
                    ? const Icon(Icons.check)
                    : null,
                onTap: () =>
                    Navigator.pop(context, (id: player.id, newName: null)),
              ),
            if (widget.selected != null)
              TextButton(
                onPressed: () =>
                    Navigator.pop(context, (id: null, newName: null)),
                child: const Text('Leave empty'),
              ),
          ],
        ),
      ),
    );
  }
}
