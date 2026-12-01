import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/food_category.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:flutter/material.dart';

class FoodThumb extends StatelessWidget {
  FoodThumb({super.key, required Food food, this.size = 44})
    : imagePath = food.imagePath,
      imageUrl = food.imageUrl,
      category = food.category,
      quick = false;

  const FoodThumb.image({
    super.key,
    required this.imagePath,
    required this.imageUrl,
    this.category,
    this.quick = false,
    this.size = 44,
  });

  final String? imagePath;
  final String? imageUrl;
  final FoodCategory? category;
  final bool quick;
  final double size;

  @override
  Widget build(BuildContext context) {
    final placeholder = EmojiBadge(
      quick ? '⚡' : (category ?? FoodCategory.other).emoji,
      size: size,
    );
    final file = FoodImages.file(imagePath);
    final Widget? image = file != null
        ? Image.file(
            file,
            key: ValueKey(imagePath),
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          )
        : imageUrl != null
        ? Image.network(
            imageUrl!,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          )
        : null;
    if (image == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.32),
      child: image,
    );
  }
}
