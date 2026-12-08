import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../domain/language.dart';

/// Couleur associée à une langue (bulles, badges).
Color languageColor(Language language) => switch (language) {
  Language.bamoun => AppTheme.bamounColor,
  Language.ewondo => AppTheme.ewondoColor,
};

/// Choix de la langue de communication (BF02, CA03).
class LanguageSelector extends StatelessWidget {
  const LanguageSelector({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final Language? value;
  final ValueChanged<Language>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<Language>(
      segments: [
        for (final language in Language.values)
          ButtonSegment(
            value: language,
            label: Text(language.label),
            icon: Icon(Icons.record_voice_over, color: languageColor(language)),
          ),
      ],
      selected: {?value},
      emptySelectionAllowed: true,
      showSelectedIcon: false,
      onSelectionChanged: onChanged == null
          ? null
          : (selection) {
              if (selection.isNotEmpty) onChanged!(selection.first);
            },
    );
  }
}

/// Petit badge indiquant une langue.
class LanguageBadge extends StatelessWidget {
  const LanguageBadge(this.language, {super.key});

  final Language language;

  @override
  Widget build(BuildContext context) {
    final color = languageColor(language);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: .5)),
      ),
      child: Text(
        language.label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
