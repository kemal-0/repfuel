import 'dart:io';

import 'package:custom_tracker/features/food_ai/data/food_ai.dart';
import 'package:custom_tracker/features/food_ai/meal_review_page.dart';
import 'package:custom_tracker/features/food_ai/reveal_page.dart';
import 'package:custom_tracker/features/food_search/data/food_search_repository.dart';
import 'package:custom_tracker/shared/ai/ai_client.dart';
import 'package:custom_tracker/shared/data/app_database.dart';
import 'package:custom_tracker/shared/widgets/ai_status.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

class EstimatePage extends StatefulWidget {
  const EstimatePage({
    super.key,
    required this.loggedAt,
    required this.meal,
    this.startWithCamera = false,
  });

  final DateTime loggedAt;
  final String meal;
  final bool startWithCamera;

  @override
  State<EstimatePage> createState() => _EstimatePageState();
}

class _EstimatePageState extends State<EstimatePage> {
  static const maxPhotos = 4;
  static final _foods = FoodSearchRepository(AppDatabase.instance);

  final _text = TextEditingController();
  final _photos = <XFile>[];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.startWithCamera) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _add(ImageSource.camera),
      );
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _add(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = source == ImageSource.gallery
          ? await picker.pickMultiImage(
              maxWidth: 1280,
              maxHeight: 1280,
              imageQuality: 80,
              limit: maxPhotos - _photos.length,
            )
          : [
              ?await picker.pickImage(
                source: source,
                maxWidth: 1280,
                maxHeight: 1280,
                imageQuality: 80,
              ),
            ];
      if (!mounted || picked.isEmpty) return;
      setState(() {
        _photos.addAll(picked.take(maxPhotos - _photos.length));
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not open the camera or gallery.');
    }
  }

  Future<void> _estimate() async {
    final text = _text.text.trim();
    if (text.isEmpty && _photos.isEmpty) {
      setState(() => _error = 'Add a photo or describe the meal.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final images = [
        for (final photo in _photos)
          AiImage(
            bytes: await photo.readAsBytes(),
            mimeType: photo.mimeType ?? 'image/jpeg',
          ),
      ];
      final result = await const FoodAi().estimateMeal(
        text: text,
        photos: images,
        foods: await _foods.allFoods(),
      );
      if (!mounted) return;
      setState(() => _loading = false);
      if (result.items.isEmpty) {
        setState(
          () => _error = _photos.isEmpty
              ? 'No food recognised in that description.'
              : 'No food recognised. Add a few words about what it is.',
        );
        return;
      }
      if (result.items.any((item) => item.box != null)) {
        await Navigator.of(context).push<void>(
          PageRouteBuilder(
            opaque: true,
            transitionDuration: const Duration(milliseconds: 300),
            pageBuilder: (_, _, _) => RevealPage(
              photos: [for (final photo in _photos) File(photo.path)],
              items: result.items,
            ),
            transitionsBuilder: (_, animation, _, child) =>
                FadeTransition(opacity: animation, child: child),
          ),
        );
        if (!mounted) return;
      }
      final outcome = await Navigator.of(context).push<ReviewOutcome>(
        MaterialPageRoute(
          builder: (_) => MealReviewPage(
            items: result.items,
            skipped: result.skipped,
            loggedAt: widget.loggedAt,
            meal: widget.meal,
          ),
        ),
      );
      if (!mounted) return;
      if (outcome == ReviewOutcome.logged) {
        Navigator.of(context).pop(true);
      } else if (outcome == ReviewOutcome.refine) {
        _text.selection = TextSelection.collapsed(offset: _text.text.length);
      }
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is AiCancelled ? null : e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('AI estimate')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: _loading
              ? OutlinedButton(
                  onPressed: AiClient.cancel,
                  child: const Text('Cancel'),
                )
              : FilledButton.icon(
                  onPressed: _estimate,
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Estimate'),
                ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GradientCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Text('📸', style: TextStyle(fontSize: 30)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Snap the plate, write what it is, or both. Words win '
                    'when they disagree with the photo.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 104,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final photo in _photos)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Image.file(
                            File(photo.path),
                            width: 104,
                            height: 104,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: IconButton.filledTonal(
                            visualDensity: VisualDensity.compact,
                            iconSize: 16,
                            onPressed: _loading
                                ? null
                                : () => setState(() => _photos.remove(photo)),
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_photos.length < maxPhotos) ...[
                  _AddTile(
                    icon: Icons.photo_camera_outlined,
                    label: 'Camera',
                    onTap: _loading ? null : () => _add(ImageSource.camera),
                  ),
                  _AddTile(
                    icon: Icons.photo_library_outlined,
                    label: 'Gallery',
                    onTap: _loading ? null : () => _add(ImageSource.gallery),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            minLines: 3,
            maxLines: 8,
            enabled: !_loading,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Description or clarification',
              hintText:
                  'Two eggs and toast with butter. The drink is oat milk, '
                  'about 300 ml.',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Saved foods are matched and use your numbers. You check '
            'everything before it is logged.',
            style: theme.textTheme.bodySmall,
          ),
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
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: scheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: SizedBox(
            width: 104,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: scheme.primary),
                const SizedBox(height: 6),
                Text(label, style: TextStyle(color: scheme.primary)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
