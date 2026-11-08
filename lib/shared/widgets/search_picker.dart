import 'package:custom_tracker/shared/name_key.dart';
import 'package:flutter/material.dart';

class SearchPick<T> {
  const SearchPick.item(T this.item) : created = null;
  const SearchPick.created(String this.created) : item = null;

  final T? item;
  final String? created;
}

Future<SearchPick<T>?> showSearchPicker<T>({
  required BuildContext context,
  required String title,
  required List<T> items,
  required String Function(T) label,
  String Function(T)? subtitle,
  bool allowCreate = false,
}) => showModalBottomSheet<SearchPick<T>>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _SearchPicker<T>(
    title: title,
    items: items,
    label: label,
    subtitle: subtitle,
    allowCreate: allowCreate,
  ),
);

class _SearchPicker<T> extends StatefulWidget {
  const _SearchPicker({
    required this.title,
    required this.items,
    required this.label,
    required this.subtitle,
    required this.allowCreate,
  });

  final String title;
  final List<T> items;
  final String Function(T) label;
  final String Function(T)? subtitle;
  final bool allowCreate;

  @override
  State<_SearchPicker<T>> createState() => _SearchPickerState<T>();
}

class _SearchPickerState<T> extends State<_SearchPicker<T>> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final typed = _query.text.trim();
    final needle = nameKey(typed);
    final matches = widget.items
        .where((item) => nameKey(widget.label(item)).contains(needle))
        .toList();
    final exact = matches.any((item) => nameKey(widget.label(item)) == needle);
    final canCreate = widget.allowCreate && typed.isNotEmpty && !exact;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final theme = Theme.of(context);
    void create() =>
        Navigator.of(context).pop(SearchPick<T>.created(typed));

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * (keyboardOpen ? 0.95 : 0.8),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                widget.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _query,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                textInputAction: canCreate
                    ? TextInputAction.done
                    : TextInputAction.search,
                onSubmitted: (_) {
                  if (canCreate) create();
                },
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: widget.allowCreate
                      ? 'Search or type a new name'
                      : 'Search',
                  prefixIcon: const Icon(Icons.search),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            if (canCreate)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: FilledButton.tonalIcon(
                  onPressed: create,
                  icon: const Icon(Icons.add),
                  label: Text('Create "$typed"'),
                ),
              ),
            const SizedBox(height: 8),
            if (matches.isEmpty && !canCreate)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  widget.allowCreate
                      ? 'Nothing saved yet. Type a name above to add one.'
                      : typed.isEmpty
                      ? 'Nothing here yet'
                      : 'No matches',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  for (final item in matches)
                    ListTile(
                      title: Text(widget.label(item)),
                      subtitle: widget.subtitle == null
                          ? null
                          : Text(widget.subtitle!(item)),
                      onTap: () =>
                          Navigator.of(context).pop(SearchPick<T>.item(item)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
