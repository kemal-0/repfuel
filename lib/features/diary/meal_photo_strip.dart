import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:flutter/material.dart';

class MealPhotoStrip extends StatelessWidget {
  const MealPhotoStrip({super.key, required this.photos, this.onDelete});

  static const _size = 72.0;

  final List<MealPhoto> photos;
  final ValueChanged<MealPhoto>? onDelete;

  Future<void> _open(BuildContext context, MealPhoto photo) async {
    final remove = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _PhotoViewer(photo: photo, canDelete: onDelete != null),
      ),
    );
    if (remove == true) onDelete?.call(photo);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _size,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: photos.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final file = FoodImages.file(photos[index].imagePath);
          return InkWell(
            onTap: () => _open(context, photos[index]),
            borderRadius: BorderRadius.circular(8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: file == null
                  ? const SizedBox.square(dimension: _size)
                  : Image.file(
                      file,
                      width: _size,
                      height: _size,
                      fit: BoxFit.cover,
                      cacheWidth: 216,
                      errorBuilder: (_, _, _) => const SizedBox.square(
                        dimension: _size,
                        child: Icon(Icons.broken_image_outlined),
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.photo, required this.canDelete});

  final MealPhoto photo;
  final bool canDelete;

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this photo?'),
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
    if (confirmed == true && context.mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = FoodImages.file(photo.imagePath);
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (canDelete)
            IconButton(
              onPressed: () => _confirmDelete(context),
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete',
            ),
        ],
      ),
      body: file == null
          ? const SizedBox.shrink()
          : InteractiveViewer(
              maxScale: 5,
              child: Center(
                child: Image.file(
                  file,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.broken_image_outlined, size: 48),
                ),
              ),
            ),
    );
  }
}
