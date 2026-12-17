// Deprecated in Flutter 3.50 for package:material_ui, a separate copy whose
// widgets lose the theme and Material of apps still on this import.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Colours for status, from the app's colour scheme where it has them.
@immutable
class RosStatusColors {
  const RosStatusColors({
    required this.ok,
    required this.warn,
    required this.error,
    required this.muted,
  });

  factory RosStatusColors.of(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return RosStatusColors(
      ok: dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D),
      warn: dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
      error: scheme.error,
      muted: scheme.onSurfaceVariant,
    );
  }

  final Color ok, warn, error, muted;
}

/// Figures that line up in columns, for rates and coordinates.
const rosTabularFigures = TextStyle(
  fontFeatures: [FontFeature.tabularFigures()],
);

/// A centred line saying why a list is empty, with an optional detail.
class RosEmptyMessage extends StatelessWidget {
  const RosEmptyMessage(this.message, {this.detail, super.key});

  final String message;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, style: theme.textTheme.titleMedium),
            if (detail case final detail?) ...[
              const SizedBox(height: 8),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
