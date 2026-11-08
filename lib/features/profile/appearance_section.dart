import 'package:custom_tracker/app/theme.dart';
import 'package:custom_tracker/app/theme_controller.dart';
import 'package:flutter/material.dart';

class AppearanceSection extends StatelessWidget {
  const AppearanceSection({super.key});

  static final _themes = ThemeController.instance;

  Future<void> _pick(
    BuildContext context,
    TimeOfDay initial,
    void Function(TimeOfDay) onPicked,
  ) async {
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) onPicked(picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: _themes,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Appearance', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          SegmentedButton<AppThemeMode>(
            segments: [
              for (final mode in AppThemeMode.values)
                ButtonSegment(value: mode, label: Text(mode.label)),
            ],
            selected: {_themes.mode},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                _themes.setMode(selection.first),
          ),
          if (_themes.mode == AppThemeMode.scheduled) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Dark from'),
              trailing: Text(_themes.darkFrom.format(context)),
              onTap: () => _pick(
                context,
                _themes.darkFrom,
                (time) => _themes.setSchedule(from: time),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Light from'),
              trailing: Text(_themes.darkTo.format(context)),
              onTap: () => _pick(
                context,
                _themes.darkTo,
                (time) => _themes.setSchedule(to: time),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final palette in AppPalette.values)
                ChoiceChip(
                  avatar: CircleAvatar(
                    backgroundColor: palette.swatch(theme.brightness),
                  ),
                  label: Text(palette.label),
                  showCheckmark: false,
                  selected: _themes.palette == palette,
                  onSelected: (_) => _themes.setPalette(palette),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
