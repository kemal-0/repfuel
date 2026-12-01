import 'package:custom_tracker/features/diary/data/diary_repository.dart';
import 'package:custom_tracker/shared/models/food_entry.dart';
import 'package:custom_tracker/shared/widgets/food_thumb.dart';
import 'package:custom_tracker/shared/widgets/playful.dart';
import 'package:flutter/material.dart';

class DiaryItemTile extends StatelessWidget {
  const DiaryItemTile({
    super.key,
    required this.item,
    this.onTap,
    this.trailing,
  });

  final DiaryItem item;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      leading: FoodThumb.image(
        imagePath: item.imagePath,
        imageUrl: item.imageUrl,
        category: item.category,
        quick: item.isText,
      ),
      title: Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.detail),
          if (item.tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  if (item.inFoods)
                    const TagChip('My food', icon: Icons.bookmark),
                  if (item.origin == EntryOrigin.ai)
                    TagChip(
                      'AI estimate',
                      icon: Icons.auto_awesome,
                      color: scheme.tertiary,
                    ),
                  if (item.origin == EntryOrigin.preset)
                    TagChip(
                      item.originLabel == null
                          ? 'Preset'
                          : 'From ${item.originLabel}',
                      icon: Icons.bookmarks_outlined,
                      color: scheme.secondary,
                    ),
                ],
              ),
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${item.calories.round()} kcal',
            style: theme.textTheme.titleSmall,
          ),
          ?trailing,
        ],
      ),
    );
  }
}
