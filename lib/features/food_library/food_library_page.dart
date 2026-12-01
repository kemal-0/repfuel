import 'package:custom_tracker/features/food_library/data/food_library.dart';
import 'package:custom_tracker/features/food_library/data/food_library_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/food_category.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:flutter/material.dart';

class FoodLibraryPage extends StatefulWidget {
  const FoodLibraryPage({super.key, this.repository});

  final FoodLibraryRepository? repository;

  @override
  State<FoodLibraryPage> createState() => _FoodLibraryPageState();
}

class _FoodLibraryPageState extends State<FoodLibraryPage> {
  late final FoodLibraryRepository _repository =
      widget.repository ?? FoodLibraryRepository(AppDatabase.instance);

  final _query = TextEditingController();

  List<LibrarySource> _sources = FoodLibraryRepository.bundled;
  LibrarySource _current = FoodLibraryRepository.bundled.first;
  FoodLibrary? _library;
  LibrarySelection? _selection;
  FoodCategory? _category;
  String? _error;
  bool _importing = false;
  var _imported = 0;

  @override
  void initState() {
    super.initState();
    _open(_current);
    _repository.catalog().then((sources) {
      if (mounted) setState(() => _sources = sources);
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _open(LibrarySource source) async {
    setState(() {
      _current = source;
      _library = null;
      _selection = null;
      _category = null;
      _error = null;
    });
    try {
      final library = await _repository.load(source);
      final existing = await _repository.existingKeys();
      if (!mounted || _current != source) return;
      setState(() {
        _library = library;
        _selection = LibrarySelection(library.foods, existing: existing);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error'.replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _pickSource() async {
    final picked = await showModalBottomSheet<LibrarySource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final source in _sources)
              ListTile(
                leading: Icon(
                  source.bundled
                      ? Icons.inventory_2_outlined
                      : Icons.cloud_download_outlined,
                ),
                title: Text(source.name),
                subtitle: Text(
                  [
                    if (source.description.isNotEmpty) source.description,
                    if (source.foodCount != null) '${source.foodCount} foods',
                    source.bundled ? 'In the app' : 'Downloads from GitHub',
                  ].join(' · '),
                ),
                selected: source.id == _current.id,
                onTap: () => Navigator.of(context).pop(source),
              ),
          ],
        ),
      ),
    );
    if (picked != null && picked.id != _current.id) await _open(picked);
  }

  Future<void> _import() async {
    final selection = _selection!;
    final chosen = selection.chosen;
    setState(() => _importing = true);
    final ImportResult result;
    try {
      result = await _repository.import(chosen);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
    if (!mounted) return;
    final added = result.added.length;
    setState(() {
      selection.markImported(chosen);
      _imported += added;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Imported $added ${added == 1 ? 'food' : 'foods'}'
          '${result.skipped > 0 ? ', ${result.skipped} already there' : ''}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_imported);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Import foods'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.storage_outlined),
              title: Text(_current.name),
              trailing: _sources.length > 1
                  ? const Icon(Icons.expand_more)
                  : null,
              onTap: _sources.length > 1 ? _pickSource : null,
            ),
          ),
        ),
        bottomNavigationBar: _selection == null ? null : _bottomBar(context),
        body: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: () => _open(_current),
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    final selection = _selection;
    final library = _library;
    if (selection == null || library == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final visible = selection.visible(query: _query.text, category: _category);
    final categories = [
      for (final category in FoodCategory.values)
        if (library.foods.any((food) => food.category == category)) category,
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _query,
            keyboardType: TextInputType.text,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Search foods or cuisines',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: const Text('All'),
                  selected: _category == null,
                  onSelected: (_) => setState(() => _category = null),
                ),
              ),
              for (final category in categories)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text('${category.emoji} ${category.label}'),
                    selected: _category == category,
                    onSelected: (on) =>
                        setState(() => _category = on ? category : null),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${visible.length} shown · ${selection.count} selected',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              TextButton(
                onPressed: () => setState(() => selection.selectAll(visible)),
                child: const Text('Select all'),
              ),
              TextButton(
                onPressed: () => setState(() => selection.selectNone(visible)),
                child: const Text('None'),
              ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? const Center(child: Text('No foods match'))
              : ListView.builder(
                  itemCount: visible.length,
                  itemBuilder: (context, index) =>
                      _tile(context, selection, visible[index]),
                ),
        ),
      ],
    );
  }

  Widget _tile(
    BuildContext context,
    LibrarySelection selection,
    LibraryFood food,
  ) {
    final existing = selection.isExisting(food);
    final main = food.main;
    final details = [
      '${main.calories.round()} kcal',
      'P ${main.protein.round()}',
      'C ${main.carbs.round()}',
      'F ${main.fat.round()}',
      '/ 100 ${food.basis.label}',
    ].join(' ');
    final extras = [
      if (food.cuisine != 'Global') food.cuisine,
      if (food.variants.length > 1)
        food.variants.map((v) => v.label ?? 'plain').join(', '),
      if (existing) 'Already in your foods',
    ].join(' · ');

    return CheckboxListTile(
      value: existing || selection.isSelected(food),
      onChanged: existing
          ? null
          : (_) => setState(() => selection.toggle(food)),
      secondary: EmojiBadge((food.category ?? FoodCategory.other).emoji),
      title: Text(food.name),
      subtitle: Text(extras.isEmpty ? details : '$details\n$extras'),
      isThreeLine: extras.isNotEmpty,
    );
  }

  Widget _bottomBar(BuildContext context) {
    final count = _selection!.count;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: count == 0 || _importing ? null : _import,
            child: Text(
              _importing
                  ? 'Importing…'
                  : count == 0
                  ? 'Select foods to import'
                  : 'Import $count ${count == 1 ? 'food' : 'foods'}',
            ),
          ),
        ),
      ),
    );
  }
}
