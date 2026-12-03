import 'package:custom_tracker/features/diary/amount_sheet.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/features/food_search/food_search_page.dart';
import 'package:custom_tracker/features/presets/data/preset_repository.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/widgets/food_thumb.dart';
import 'package:custom_tracker/shared/widgets/image_source_sheet.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:flutter/material.dart';

final _presets = PresetRepository(AppDatabase.instance);
final _foods = FoodSearchRepository(AppDatabase.instance);

class PresetImage extends StatelessWidget {
  const PresetImage({super.key, required this.preset, this.size = 56});

  final Preset preset;
  final double size;

  @override
  Widget build(BuildContext context) {
    final file = FoodImages.file(preset.imagePath);
    if (file == null) {
      return EmojiBadge(
        preset.items.firstOrNull?.food.category?.emoji ?? '🥣',
        size: size,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.3),
      child: Image.file(
        file,
        key: ValueKey(preset.imagePath),
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }
}

Future<Preset?> showPresetPicker(BuildContext context) =>
    showModalBottomSheet<Preset>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _PresetPicker(),
    );

class _PresetPicker extends StatefulWidget {
  const _PresetPicker();

  @override
  State<_PresetPicker> createState() => _PresetPickerState();
}

class _PresetPickerState extends State<_PresetPicker> {
  List<Preset>? _list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await _presets.all();
    if (mounted) setState(() => _list = list);
  }

  Future<void> _create() async {
    final saved = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const PresetEditPage()));
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = _list;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text('Presets', style: theme.textTheme.titleLarge),
                ),
                TextButton.icon(
                  onPressed: _create,
                  icon: const Icon(Icons.add),
                  label: const Text('New'),
                ),
              ],
            ),
          ),
          if (list == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 16, 24, 40),
              child: Text(
                'Presets are meals you make the same way every time, like an '
                'oat bowl. Create one and log it in one tap.',
                textAlign: TextAlign.center,
              ),
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 16),
                children: [
                  for (final preset in list)
                    ListTile(
                      leading: PresetImage(preset: preset, size: 48),
                      title: Text(preset.name),
                      subtitle: Text(
                        '${preset.items.length} ingredients · '
                        '${preset.calories.round()} kcal',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).pop(preset),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

Future<PresetItem?> _pickItem(BuildContext context, {PresetItem? item}) async {
  var food = item?.food;
  if (food == null) {
    final picked = await Navigator.of(context)
        .push<Food>(MaterialPageRoute(builder: (_) => const FoodSearchPage()));
    if (picked == null || picked.id == null || !context.mounted) return null;
    food = picked;
  }
  final root = food.parentId == null ? food : await _foods.byId(food.parentId!);
  final variants = root == null
      ? <Food>[food]
      : [root, ...await _foods.variantsOf(root.id!)];
  if (!context.mounted) return null;
  final result = await showAmountSheet(
    context: context,
    title: root?.name ?? food.displayName,
    basis: food.basis,
    per100: food.per100,
    pieceSize: food.pieceSize,
    cupGrams: food.cupGrams,
    initialAmount: item?.enteredAmount ?? item?.grams,
    initialUnit: item?.enteredUnit,
    initialBase: item?.grams,
    variants: variants,
    selected: food,
    savesPieceSize: true,
  );
  if (result == null) return null;
  final chosen = result.food ?? food;
  if (result.newPieceSize != null) {
    await _foods.setPieceSize(chosen.id!, result.newPieceSize!);
  }
  return PresetItem(
    id: item?.id,
    food: chosen,
    grams: result.base,
    enteredAmount: result.amount,
    enteredUnit: result.unit,
  );
}

class PresetLogPage extends StatefulWidget {
  const PresetLogPage({
    super.key,
    required this.preset,
    required this.loggedAt,
    required this.meal,
  });

  final Preset preset;
  final DateTime loggedAt;
  final String meal;

  @override
  State<PresetLogPage> createState() => _PresetLogPageState();
}

class _PresetLogPageState extends State<PresetLogPage> {
  late final _items = [
    for (final item in widget.preset.items)
      PresetItem(
        id: item.id,
        food: item.food,
        grams: item.grams,
        enteredAmount: item.enteredAmount,
        enteredUnit: item.enteredUnit,
      ),
  ];
  bool _saving = false;

  Future<void> _edit(int index) async {
    final updated = await _pickItem(context, item: _items[index]);
    if (updated != null) setState(() => _items[index] = updated);
  }

  Future<void> _add() async {
    final item = await _pickItem(context);
    if (item != null) setState(() => _items.add(item));
  }

  Future<void> _log() async {
    setState(() => _saving = true);
    await atLeast(
      _presets.log(
        widget.preset,
        _items,
        loggedAt: widget.loggedAt,
        meal: widget.meal,
      ),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = _items.fold<double>(0, (sum, item) => sum + item.calories);
    return Scaffold(
      appBar: AppBar(title: Text(widget.preset.name)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: _items.isEmpty || _saving ? null : _log,
            icon: const Icon(Icons.check),
            label: Text('Log ${total.round()} kcal'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              PresetImage(preset: widget.preset, size: 72),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Change amounts or drop ingredients for this time only. '
                  'The preset stays as it is.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < _items.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: FoodThumb(food: _items[i].food),
              title: Text(_items[i].food.displayName),
              subtitle: Text(_items[i].amountLabel),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${_items[i].calories.round()} kcal'),
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    tooltip: 'Remove',
                    onPressed: () => setState(() => _items.removeAt(i)),
                  ),
                ],
              ),
              onTap: () => _edit(i),
            ),
          TextButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: const Text('Add an ingredient'),
          ),
        ],
      ),
    );
  }
}

class PresetEditPage extends StatefulWidget {
  const PresetEditPage({super.key, this.preset, this.initialItems});

  final Preset? preset;
  final List<PresetItem>? initialItems;

  @override
  State<PresetEditPage> createState() => _PresetEditPageState();
}

class _PresetEditPageState extends State<PresetEditPage> {
  late final _name = TextEditingController(text: widget.preset?.name ?? '');
  late String? _image = widget.preset?.imagePath;
  late final List<PresetItem> _items = [
    ...?widget.preset?.items,
    ...?widget.initialItems,
  ];

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final name = await pickFoodImage(
      context,
      query: _name.text,
      removable: _image != null,
    );
    if (name == null || !mounted) return;
    setState(() => _image = name == removedPhoto ? null : name);
  }

  Future<void> _edit(int index) async {
    final updated = await _pickItem(context, item: _items[index]);
    if (updated != null) setState(() => _items[index] = updated);
  }

  Future<void> _add() async {
    final item = await _pickItem(context);
    if (item != null) setState(() => _items.add(item));
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _items.isEmpty) return;
    await _presets.save(
      Preset(
        id: widget.preset?.id,
        name: name,
        imagePath: _image,
        items: _items,
      ),
    );
    final old = widget.preset?.imagePath;
    if (old != _image) await FoodImages.delete(old);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${widget.preset!.name}?'),
        content: const Text('Meals already logged from it stay in your diary.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _presets.delete(widget.preset!);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final total = _items.fold<double>(0, (sum, item) => sum + item.calories);
    final draft = Preset(name: _name.text, imagePath: _image, items: _items);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.preset == null ? 'New preset' : 'Edit preset'),
        actions: [
          if (widget.preset != null)
            IconButton(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete',
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: FilledButton(
            onPressed: _name.text.trim().isEmpty || _items.isEmpty
                ? null
                : _save,
            child: Text('Save · ${total.round()} kcal'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: _pickImage,
                child: PresetImage(preset: draft, size: 72),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    hintText: 'Oat bowl',
                  ),
                ),
              ),
            ],
          ),
          TextButton(
            onPressed: _pickImage,
            child: Text(_image == null ? 'Add a photo' : 'Change photo'),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _items.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: FoodThumb(food: _items[i].food),
              title: Text(_items[i].food.displayName),
              subtitle: Text(_items[i].amountLabel),
              trailing: IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => setState(() => _items.removeAt(i)),
              ),
              onTap: () => _edit(i),
            ),
          OutlinedButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: const Text('Add an ingredient'),
          ),
        ],
      ),
    );
  }
}

class PresetsPage extends StatefulWidget {
  const PresetsPage({super.key});

  @override
  State<PresetsPage> createState() => _PresetsPageState();
}

class _PresetsPageState extends State<PresetsPage> {
  List<Preset>? _list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await _presets.all();
    if (mounted) setState(() => _list = list);
  }

  Future<void> _open([Preset? preset]) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PresetEditPage(preset: preset)),
    );
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      appBar: AppBar(title: const Text('Meal presets')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _open,
        icon: const Icon(Icons.add),
        label: const Text('New preset'),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : list.isEmpty
          ? const Center(child: Text('No presets yet'))
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                for (final preset in list)
                  ListTile(
                    leading: PresetImage(preset: preset, size: 48),
                    title: Text(preset.name),
                    subtitle: Text(
                      preset.items.map((i) => i.food.displayName).join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text('${preset.calories.round()} kcal'),
                    onTap: () => _open(preset),
                  ),
              ],
            ),
    );
  }
}
