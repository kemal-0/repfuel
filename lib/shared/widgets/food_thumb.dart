import 'package:custom_tracker/shared/data/food_images.dart';
import 'package:custom_tracker/shared/models/food.dart';
import 'package:flutter/material.dart';

class FoodThumb extends StatelessWidget {
  const FoodThumb({super.key, required this.food, this.fallback});

  final Food food;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final placeholder =
        fallback ??
        Icon(food.isCustom ? Icons.edit_note : Icons.fastfood, size: 28);
    final file = FoodImages.file(food.imagePath);
    final Widget? image = file != null
        ? Image.file(
            file,
            width: 40,
            height: 40,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          )
        : food.imageUrl != null
        ? Image.network(
            food.imageUrl!,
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
