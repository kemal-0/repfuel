import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:flutter/material.dart';

class FoodThumb extends StatelessWidget {
  FoodThumb({super.key, required Food food, this.fallback})
    : imagePath = food.imagePath,
      imageUrl = food.imageUrl,
      isCustom = food.isCustom;

  const FoodThumb.image({
    super.key,
    required this.imagePath,
    required this.imageUrl,
    required this.fallback,
  }) : isCustom = false;

  final String? imagePath;
  final String? imageUrl;
  final bool isCustom;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final placeholder =
        fallback ??
        Icon(isCustom ? Icons.edit_note : Icons.fastfood, size: 28);
    final file = FoodImages.file(imagePath);
    final Widget? image = file != null
        ? Image.file(
            file,
            width: 40,
            height: 40,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          )
        : imageUrl != null
        ? Image.network(
            imageUrl!,
            width: 40,
            height: 40,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          )
        : null;
    if (image == null) return SizedBox(width: 40, child: placeholder);
    return ClipRRect(borderRadius: BorderRadius.circular(6), child: image);
  }
}
