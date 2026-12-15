import 'package:material_ui/material_ui.dart';

import '../appearance.dart';
import 'workbench_strings.dart';

/// Only display metadata crosses into the picker. Never fetch card bodies.
@immutable
class ScheduleCardOption {
  const ScheduleCardOption({
    required this.id,
    required this.title,
    required this.categoryLabel,
    required this.icon,
    required this.color,
  });

  final String id;
  final String title;
  final String categoryLabel;
  final IconData icon;
  final Color color;
}

/// Keep a bounded projection for a day's events or the active countdowns.
Map<String, ScheduleCardOption> linkedCardDetails(
  List<ScheduleCardOption> cards,
  Iterable<String?> linkedIds,
) {
  final needed = linkedIds.whereType<String>().toSet();
  final linked = <String, ScheduleCardOption>{};
  if (needed.isEmpty) return linked;
  for (final card in cards) {
    if (needed.remove(card.id)) linked[card.id] = card;
    if (needed.isEmpty) break;
  }
  return linked;
}

/// A null route result is cancellation. Only the explicit unlink row can
/// return a choice whose id is null.
typedef _Selection = ({String? id});

class LinkedCardPicker extends StatefulWidget {
  const LinkedCardPicker({
    super.key,
    required this.cards,
    required this.selectedId,
    required this.onChanged,
    this.focusMinutes,
  });

  final List<ScheduleCardOption> cards;
  final String? selectedId;
  final ValueChanged<ScheduleCardOption?> onChanged;
  final int Function(String id)? focusMinutes;

  @override
  State<LinkedCardPicker> createState() => _LinkedCardPickerState();
}

class _LinkedCardPickerState extends State<LinkedCardPicker> {
  ScheduleCardOption? _selected;

  ScheduleCardOption? _find(String? id) =>
      id == null ? null : widget.cards.where((c) => c.id == id).firstOrNull;

  @override
  void initState() {
    super.initState();
    _selected = _find(widget.selectedId);
  }

  @override
  void didUpdateWidget(LinkedCardPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedId != widget.selectedId ||
        !identical(oldWidget.cards, widget.cards)) {
      _selected = _find(widget.selectedId);
    }
  }

  Future<void> _open() async {
    final before = widget.selectedId;
    final cards = widget.cards;
    final minutes = widget.focusMinutes;
    final result = await showStudioDialog<_Selection>(
      context: context,
      builder: (_) =>
          _CardSearch(cards: cards, selectedId: before, focusMinutes: minutes),
    );
    if (!mounted || result == null || before != widget.selectedId) return;
    final current = _find(result.id);
    // Preserve the existing association when the selected card disappears.
    if (result.id != null && current == null) return;
    widget.onChanged(current);
  }

  @override
  Widget build(BuildContext context) {
    final s = WorkbenchStrings.of(context);
    final p = AppearanceScope.of(context);
    final timer = widget.focusMinutes != null;
    final card = _selected;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: _open,
        borderRadius: p.borderRadius(8),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: timer ? s.timerLinkCard : s.scheduleLinkCardLabel,
            isDense: timer,
            contentPadding: timer
                ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                : null,
          ),
          child: Row(
            children: [
              if (card != null) ...[
                Icon(card.icon, size: 15, color: card.color),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  card == null
                      ? (timer ? s.timerNoCard : s.scheduleNoLinkedCard)
                      : _label(card, widget.focusMinutes),
                  style: TextStyle(fontSize: timer ? 11 : 14, color: p.ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(Icons.arrow_drop_down, size: 18, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}

String _label(ScheduleCardOption card, int Function(String)? focusMinutes) {
  if (focusMinutes == null) return '[${card.categoryLabel}] ${card.title}';
  final minutes = focusMinutes(card.id);
  return minutes > 0 ? '${card.title} (${minutes}m)' : card.title;
}

class _CardSearch extends StatefulWidget {
  const _CardSearch({
    required this.cards,
    required this.selectedId,
    required this.focusMinutes,
  });
  final List<ScheduleCardOption> cards;
  final String? selectedId;
  final int Function(String id)? focusMinutes;

  @override
  State<_CardSearch> createState() => _CardSearchState();
}

class _CardSearchState extends State<_CardSearch> {
  String _query = '';
  List<ScheduleCardOption> get _cards => _matches ?? widget.cards;
  List<ScheduleCardOption>? _matches;

  void _search(String value) {
    final query = value.trim().toLowerCase();
    if (query == _query) return;
    // Extending a query can only narrow its previous results.
    final source = query.startsWith(_query) ? _cards : widget.cards;
    setState(() {
      _query = query;
      _matches = query.isEmpty
          ? null
          : source
                .where(
                  (c) =>
                      c.title.toLowerCase().contains(query) ||
                      c.categoryLabel.toLowerCase().contains(query) ||
                      c.id.toLowerCase().contains(query),
                )
                .toList(growable: false);
    });
  }

  void _choose(String? id) {
    if (ModalRoute.isCurrentOf(context) == true) {
      Navigator.pop<_Selection>(context, (id: id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = WorkbenchStrings.of(context);
    final p = AppearanceScope.of(context);
    final timer = widget.focusMinutes != null;
    final room =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    return StudioDialog(
      icon: Icons.link,
      title: timer ? s.timerLinkCard : s.scheduleLinkCardLabel,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('linked-card-search'),
            autofocus: true,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: s.linkedCardSearch,
            ),
            onChanged: _search,
            onSubmitted: (_) {
              if (_query.isNotEmpty && _cards.length == 1) {
                _choose(_cards.single.id);
              }
            },
          ),
          if (_query.isEmpty)
            ListTile(
              key: const ValueKey('linked-card-none'),
              leading: const Icon(Icons.link_off),
              title: Text(timer ? s.timerNoCard : s.scheduleNoLinkedCard),
              selected: widget.selectedId == null,
              onTap: () => _choose(null),
            ),
          SizedBox(
            height: (room - 330).clamp(138.0, 350.0),
            child: _cards.isEmpty
                ? Center(child: Text(s.linkedCardEmpty))
                : ListView.builder(
                    key: ValueKey(_query),
                    primary: false,
                    itemCount: _cards.length,
                    itemBuilder: (context, i) {
                      final card = _cards[i];
                      final selected = card.id == widget.selectedId;
                      return ListTile(
                        key: ValueKey(('linked-card', card.id)),
                        leading: Icon(card.icon, color: card.color),
                        title: Text(
                          _label(card, widget.focusMinutes),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          card.id,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.muted, fontSize: 12),
                        ),
                        selected: selected,
                        trailing: selected ? const Icon(Icons.check) : null,
                        onTap: () => _choose(card.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
