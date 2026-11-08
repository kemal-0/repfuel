import 'dart:io';

import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/features/food_ai/meal_review_page.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/features/food_search/data/off_api.dart';
import 'package:custom_tracker/features/photo_meal/data/meal_ai.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/day_key.dart';
import 'package:custom_tracker/shared/widgets/ai_status.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class PhotoMealPage extends StatefulWidget {
  const PhotoMealPage({super.key, required this.date, this.meal});

  final DateTime date;
  final String? meal;

  @override
  State<PhotoMealPage> createState() => _PhotoMealPageState();
}

class _PhotoMealPageState extends State<PhotoMealPage> {
  static const _api = MealAi();
  static final _foods = FoodSearchRepository(
    const OffApi(),
    AppDatabase.instance,
  );

  final _picker = ImagePicker();

  File? _photo;
  bool _loading = false;
  String? _error;

  Future<void> _pick(ImageSource source) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1280,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    setState(() {
      _photo = File(picked.path);
      _loading = true;
      _error = null;
    });

    try {
      final bytes = await picked.readAsBytes();
      final items = await _api.analyse(
        imageBytes: bytes,
        mimeType: picked.mimeType ?? 'image/jpeg',
      );
      if (!mounted) return;
      setState(() => _loading = false);
      if (items.isEmpty) {
        setState(() => _error = 'No food recognised in that photo.');
        return;
      }
      final foods = await _foods.allFoods();
      if (!mounted) return;
      final drafts = resolveMealItems([
        for (final item in items)
          {
            'food_id': null,
            'name': item.name,
            'grams': item.grams,
            'calories_per_100g': item.caloriesPer100g,
            'protein_per_100g': item.proteinPer100g,
            'carbs_per_100g': item.carbsPer100g,
            'fat_per_100g': item.fatPer100g,
          },
      ], foods);
      for (final draft in drafts) {
        draft.addToFoods = false;
      }
      final logged = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => MealReviewPage(
            items: drafts,
            loggedAt: _timestamp(),
            meal: widget.meal ?? unassignedMeal,
          ),
        ),
      );
      if (logged == true && mounted) Navigator.of(context).pop(true);
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  DateTime _timestamp() {
    final now = DateTime.now();
    return dayStart(widget.date) == dayStart(now)
        ? now
        : widget.date.add(const Duration(hours: 12));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Estimate from photo')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_photo != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(_photo!, height: 200, fit: BoxFit.cover),
            ),
          if (_photo != null) const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera),
                  label: const Text('Camera'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Gallery'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: AiStatus()),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }
}
