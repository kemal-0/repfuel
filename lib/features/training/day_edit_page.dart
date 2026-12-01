import 'dart:async';

import 'package:custom_tracker/features/training/data/training_repository.dart';
import 'package:custom_tracker/features/training/data/weight_steps.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/widgets/search_picker.dart';
import 'package:flutter/material.dart';

class DayEditPage extends StatefulWidget {
  const DayEditPage({super.key, required this.day});

  final ProgramDay day;

  @override
  State<DayEditPage> createState() => _DayEditPageState();
}

class _DayEditPageState extends State<DayEditPage> {
  static final _repository = TrainingRepository(AppDatabase.instance);

  late final _nameController = TextEditingController(text: widget.day.name);

  List<SlotDraft> _slots = [];
  List<SlotDraft> _moved = [];
  List<ProgramDay> _allDays = const [];
  List<ExerciseDef> _catalog = const [];
  String _baseline = '';
  bool _loading = true;
  bool _saving = false;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String get _signature => [
    _nameController.text.trim(),
    for (final slot in [..._slots, ..._moved]) slot.signature,
  ].join('\n');

  bool get _dirty => !_loading && _signature != _baseline;

  Future<void> _load() async {
    final days = await _repository.days();
    final catalog = await _repository.catalog();
    if (!mounted) return;
    final day = days.firstWhere(
      (candidate) => candidate.id == widget.day.id,
      orElse: () => widget.day,
    );
    setState(() {
      _allDays = days;
      _catalog = catalog;
      _nameController.text = day.name;
      _slots = day.exercises.map(SlotDraft.of).toList();
      _moved = [];
      _baseline = _signature;
      _loading = false;
    });
  }

  Future<bool> _save() async {
    final name = _nameController.text.trim();
    if (_slots.isNotEmpty && (name.isEmpty || isReservedDayName(name))) {
      setState(
        () => _nameError = name.isEmpty
            ? 'Name this workout day'
            : 'Rest is reserved for days with no exercises',
      );
      return false;
    }
    setState(() => _saving = true);
    await _repository.saveDay(
      dayId: widget.day.id,
      name: _nameController.text,
      slots: [..._slots, ..._moved],
    );
    unawaited(fillWeightSteps(_repository));
    if (!mounted) return false;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(const SnackBar(content: Text('Day saved')));
    await _load();
    if (mounted) setState(() => _saving = false);
    return true;
  }

  Future<String?> _askUnsaved() => showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Discard changes?'),
      content: const Text('Your edits to this day have not been saved.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Keep editing'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop('discard'),
          child: const Text('Discard'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop('save'),
          child: const Text('Save'),
        ),
      ],
    ),
  );

  Future<void> _leave() async {
    final choice = await _askUnsaved();
    if (!mounted || choice == null) return;
    if (choice == 'save' && !await _save()) return;
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _discard() async {
    final choice = await _askUnsaved();
    if (!mounted || choice == null) return;
    if (choice == 'save') {
      await _save();
    } else {
      setState(() => _loading = true);
      await _load();
    }
  }

  Future<void> _editSlot({SlotDraft? existing}) async {
    final result = await showDialog<SlotDraft>(
      context: context,
      builder: (_) => _SlotDialog(
        existing: existing,
        dayId: widget.day.id,
        catalog: _catalog,
      ),
    );
    if (result == null) return;
    setState(() {
      if (existing == null) {
        _slots.add(result);
      } else {
        _slots[_slots.indexOf(existing)] = result;
      }
    });
  }

  Future<void> _move(SlotDraft slot) async {
    final target = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('Move to which day?'),
            ),
            for (final day in _allDays)
              if (day.id != widget.day.id)
                ListTile(
                  title: Text(day.label),
                  subtitle: Text(day.displayName),
                  onTap: () => Navigator.of(context).pop(day.id),
                ),
          ],
        ),
      ),
    );
    if (target == null) return;
    setState(() {
      _slots.remove(slot);
      slot.dayId = target;
      _moved.add(slot);
    });
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      final moved = _slots.removeAt(oldIndex);
      _slots.insert(newIndex, moved);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dirty = _dirty;

    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.day.label)),
        floatingActionButton: FloatingActionButton(
          onPressed: () => _editSlot(),
          child: const Icon(Icons.add),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  if (dirty)
                    Container(
                      color: theme.colorScheme.surfaceContainerHigh,
                      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                      child: Row(
                        children: [
                          const Expanded(child: Text('Unsaved changes')),
                          TextButton(
                            onPressed: _saving ? null : _discard,
                            child: const Text('Discard'),
                          ),
                          const SizedBox(width: 4),
                          FilledButton(
                            onPressed: _saving ? null : _save,
                            child: const Text('Save'),
                          ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: TextField(
                      controller: _nameController,
                      keyboardType: TextInputType.text,
                      onChanged: (_) => setState(() => _nameError = null),
                      decoration: InputDecoration(
                        labelText: 'Day name',
                        helperText:
                            'A day with no exercises is called Rest by default',
                        errorText: _nameError,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  Expanded(
                    child: _slots.isEmpty
                        ? const Center(child: Text('No exercises yet'))
                        : DragBoundary(
                            child: ReorderableListView.builder(
                              dragBoundaryProvider: (context) =>
                                  DragBoundary.forRectOf(context),
                              padding: const EdgeInsets.only(bottom: 96),
                              itemCount: _slots.length,
                              onReorderItem: _onReorder,
                              itemBuilder: (context, index) {
                                final slot = _slots[index];
                                return ListTile(
                                  key: ObjectKey(slot),
                                  leading: ReorderableDragStartListener(
                                    index: index,
                                    child: const Icon(Icons.drag_handle),
                                  ),
                                  title: Text(slot.name),
                                  subtitle: Text(
                                    [
                                      slot.scheme,
                                      slot.kind.label,
                                      if (slot.rest != null)
                                        'Rest ${slot.rest!.clockLabel}',
                                    ].join('  ·  '),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.swap_horiz),
                                        tooltip: 'Move to another day',
                                        onPressed: () => _move(slot),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline),
                                        tooltip: 'Remove from this day',
                                        onPressed: () =>
                                            setState(() => _slots.remove(slot)),
                                      ),
                                    ],
                                  ),
                                  onTap: () => _editSlot(existing: slot),
                                );
                              },
                            ),
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _SlotDialog extends StatefulWidget {
  const _SlotDialog({
    required this.existing,
    required this.dayId,
    required this.catalog,
  });

  final SlotDraft? existing;
  final int dayId;
  final List<ExerciseDef> catalog;

  @override
  State<_SlotDialog> createState() => _SlotDialogState();
}

class _SlotDialogState extends State<_SlotDialog> {
  late String _name = widget.existing?.name ?? '';
  late int? _defId = widget.existing?.defId;
  late ExerciseKind _kind = widget.existing?.kind ?? ExerciseKind.weighted;

  late final _sets = TextEditingController(
    text: (widget.existing?.sets ?? 3).toString(),
  );
  late final _target = TextEditingController(
    text: widget.existing?.target.label ?? '8-12',
  );
  late final _rest = TextEditingController(
    text: widget.existing?.rest == null
        ? ''
        : '${widget.existing!.rest!.min}-${widget.existing!.rest!.max}',
  );

  String? _nameError;
  String? _setsError;
  String? _targetError;
  String? _restError;

  ExerciseDef? get _def =>
      widget.catalog.where((def) => def.id == _defId).firstOrNull;

  bool get _kindLocked => (_def?.logCount ?? 0) > 0;

  @override
  void dispose() {
    _sets.dispose();
    _target.dispose();
    _rest.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final pick = await showSearchPicker<ExerciseDef>(
      context: context,
      title: 'Exercise',
      items: widget.catalog,
      label: (def) => def.name,
      subtitle: (def) => def.kind.label,
      allowCreate: true,
    );
    if (pick == null) return;
    setState(() {
      _nameError = null;
      if (pick.item != null) {
        _name = pick.item!.name;
        _defId = pick.item!.id;
        _kind = pick.item!.kind;
      } else {
        _name = pick.created!;
        _defId = null;
      }
    });
  }

  void _save() {
    final sets = int.tryParse(_sets.text.trim());
    final target = TargetRange.parse(_target.text);
    final restText = _rest.text.trim();
    final rest = restText.isEmpty ? null : TargetRange.parse(restText);
    setState(() {
      _nameError = _name.isEmpty ? 'Choose an exercise' : null;
      _setsError = sets == null || sets < 1 || sets > 20 ? '1 to 20' : null;
      _targetError = target == null ? 'Use a number or range, like 8-12' : null;
      _restError = restText.isNotEmpty && rest == null
          ? 'Use seconds like 60-90, or 1:30-2:00'
          : null;
    });
    if (_nameError != null ||
        _setsError != null ||
        _targetError != null ||
        _restError != null) {
      return;
    }
    Navigator.of(context).pop(
      SlotDraft(
        id: widget.existing?.id,
        defId: _defId,
        dayId: widget.existing?.dayId ?? widget.dayId,
        name: _name,
        kind: _kind,
        sets: sets!,
        target: target!,
        rest: rest,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add exercise' : 'Edit exercise'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: _pick,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Exercise',
                  errorText: _nameError,
                  suffixIcon: const Icon(Icons.search),
                ),
                isEmpty: _name.isEmpty,
                child: Text(_name),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<ExerciseKind>(
              initialValue: _kind,
              key: ValueKey(_kind),
              decoration: InputDecoration(
                labelText: 'Type',
                helperText: _kindLocked
                    ? 'Locked because this exercise has logged sets'
                    : null,
              ),
              items: [
                for (final kind in ExerciseKind.values)
                  DropdownMenuItem(value: kind, child: Text(kind.label)),
              ],
              onChanged: _kindLocked
                  ? null
                  : (value) => setState(() => _kind = value ?? _kind),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _sets,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Sets',
                      errorText: _setsError,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _target,
                    keyboardType: TextInputType.text,
                    decoration: InputDecoration(
                      labelText: _kind.amountLabel,
                      hintText: '8-12',
                      errorText: _targetError,
                      errorMaxLines: 2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _rest,
              keyboardType: TextInputType.text,
              decoration: InputDecoration(
                labelText: 'Rest (optional)',
                hintText: '60-90 or 1:30-2:00',
                helperText: 'Seconds, or minutes:seconds',
                helperStyle: theme.textTheme.bodySmall,
                errorText: _restError,
                errorMaxLines: 2,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Done')),
      ],
    );
  }
}
