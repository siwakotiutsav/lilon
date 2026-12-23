import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Quick-tap toolbar right above the keyboard for Spanish special characters:
/// á é í ó ú ñ ü ¿ ¡
class SpanishAccentBar extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback? onChanged;

  static const List<String> accents = [
    'á',
    'é',
    'í',
    'ó',
    'ú',
    'ñ',
    'ü',
    '¿',
    '¡',
  ];

  const SpanishAccentBar({
    super.key,
    required this.controller,
    this.onChanged,
  });

  void _insertChar(String char) {
    HapticFeedback.selectionClick();
    final text = controller.text;
    final selection = controller.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final updated = text.replaceRange(start, end, char);
    controller.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + char.length),
    );
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      alignment: WrapAlignment.center,
      children: accents.map((ch) {
        return InkWell(
          onTap: () => _insertChar(ch),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 36,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                width: 1.8,
              ),
            ),
            child: Text(
              ch,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 17,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
