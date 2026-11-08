import 'dart:async';

import 'package:custom_tracker/features/food_search/barcode_scanner_page.dart';
import 'package:custom_tracker/features/food_search/custom_food_page.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/features/food_search/data/off_api.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/net.dart';
import 'package:custom_tracker/shared/nutrition_limits.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class FoodSearchPage extends StatefulWidget {
  const FoodSearchPage({super.key});

  @override
  State<FoodSearchPage> createState() => _FoodSearchPageState();
}

class _FoodSearchPageState extends State<FoodSearchPage> {
  static final _repository = FoodSearchRepository(
    const OffApi(),
    AppDatabase.instance,
  );

  final _controller = TextEditingController();
  final _picker = ImagePicker();

  List<Food> _results = const [];
  List<Food> _recent = const [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final recent = await _repository.recent();
    if (!mounted) return;
    setState(() => _recent = recent);
  }

  Future<void> _onQueryChanged(String value) async {
    final query = value.trim();
    if (query.isEmpty) {
      setState(() => _results = const []);
      return;
    }
    final results = await _repository.searchLocal(query);
    if (!mounted) return;
    setState(() => _results = results);
  }

  Future<void> _chooseScanSource() async {
    final source = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('Scan a barcode'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Camera'),
              onTap: () => Navigator.of(context).pop('camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Pick an image'),
              onTap: () => Navigator.of(context).pop('gallery'),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    final code = source == 'camera'
        ? await _scanWithCamera()
        : await _scanFromGallery();
    if (code == null || !mounted) return;
    await _lookup(code);
  }

  Future<String?> _scanWithCamera() => Navigator.of(context).push<String>(
    MaterialPageRoute(builder: (_) => const BarcodeScannerPage()),
  );

  Future<String?> _scanFromGallery() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return null;

    setState(() => _loading = true);
    final controller = MobileScannerController(
      autoStart: false,
      formats: const [
        BarcodeFormat.ean13,
        BarcodeFormat.ean8,
        BarcodeFormat.upcA,
        BarcodeFormat.upcE,
      ],
    );
    try {
      final capture = await controller.analyzeImage(picked.path);
      final code = capture?.barcodes
          .map((barcode) => barcode.rawValue)
          .whereType<String>()
          .where((value) => value.isNotEmpty)
          .firstOrNull;
      if (!mounted) return null;
      setState(() => _loading = false);
      if (code == null) {
        setState(() => _error = 'No barcode found in that image.');
      }
      return code;
    } catch (_) {
      if (!mounted) return null;
      setState(() {
        _loading = false;
        _error = 'Could not read that image.';
      });
      return null;
    } finally {
      await controller.dispose();
    }
  }

  Future<void> _lookup(String code) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final food = await _repository.lookupBarcode(code);
      if (!mounted) return;
      setState(() => _loading = false);
      if (food == null) {
        setState(
          () => _error =
              'Barcode $code is not in Open Food Facts. '
              'Create it as your own food.',
        );
        return;
      }
      if (isImplausibleEnergy(food.caloriesPer100g)) {
        await _offerFix(food);
        return;
      }
      Navigator.of(context).pop(food);
    } on OfflineException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'No internet connection.';
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Open Food Facts took too long. Try again.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Lookup failed. Try again.';
      });
    }
  }

  Future<void> _offerFix(Food food) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('That number looks wrong'),
        content: Text(
          '${food.name} reports ${food.caloriesPer100g.round()} kcal per '
          '100 g. Nothing edible goes above ${maxCaloriesPer100g.round()} - '
          'pure fat is 900. Open Food Facts often stores kilojoules in the '
          'calorie field, which would make this '
          '${kilojoulesToKilocalories(food.caloriesPer100g).round()} kcal.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop('anyway'),
            child: const Text('Use anyway'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('fix'),
            child: const Text('Fix it'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;

    if (choice == 'anyway') {
      Navigator.of(context).pop(food);
      return;
    }

    final fixed = await Navigator.of(context).push<Food>(
      MaterialPageRoute(builder: (_) => CustomFoodPage(food: food)),
    );
    if (fixed == null || !mounted) return;
    Navigator.of(context).pop(fixed);
  }

  Future<void> _createCustom() async {
    final food = await Navigator.of(context).push<Food>(
      MaterialPageRoute(
        builder: (_) => CustomFoodPage(initialName: _controller.text.trim()),
      ),
    );
    if (food == null || !mounted) return;
    Navigator.of(context).pop(food);
  }

  @override
  Widget build(BuildContext context) {
    final query = _controller.text.trim();
    final showing = query.isEmpty ? _recent : _results;
    final heading = query.isEmpty ? 'Recent' : 'My foods';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add food'),
        actions: [
          IconButton(
            onPressed: _chooseScanSource,
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'Scan barcode',
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: _createCustom,
            icon: const Icon(Icons.add),
            label: const Text('Create your own food'),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _controller,
              onChanged: _onQueryChanged,
              autofocus: true,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Search your foods',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Expanded(
            child: showing.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        query.isEmpty
                            ? 'Scan a barcode, take a photo, or create a food'
                            : 'No match. Create it as your own food.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView(
                    children: [
                      _SectionHeader(heading),
                      ...showing.map(
                        (food) => _FoodTile(food: food, onTap: _select),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _select(Food food) async {
    final stored = food.id != null ? food : await _repository.cache(food);
    if (!mounted) return;
    Navigator.of(context).pop(stored);
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _FoodTile extends StatelessWidget {
  const _FoodTile({required this.food, required this.onTap});

  final Food food;
  final ValueChanged<Food> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = food.source.label;

    return ListTile(
      leading: food.imageUrl == null
          ? Icon(food.isCustom ? Icons.edit_note : Icons.fastfood)
          : Image.network(
              food.imageUrl!,
              width: 40,
              height: 40,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Icon(Icons.fastfood),
            ),
      title: Row(
        children: [
          Flexible(child: Text(food.name, overflow: TextOverflow.ellipsis)),
          if (label != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(
        '${food.brand ?? 'No brand'} · '
        '${food.caloriesPer100g.round()} kcal / 100 g',
      ),
      onTap: () => onTap(food),
    );
  }
}
