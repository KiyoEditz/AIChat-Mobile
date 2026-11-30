import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Exact port of AI Chat/public/theme.js & styles.css color-mix design tokens.
class AiThemeTokens {
  final Color bgBase;
  final Color accentBase;
  final bool isLight;

  late final Color mixTarget;
  late final Color bgPrimary;
  late final Color bgSecondary;
  late final Color bgTertiary;
  late final Color bgElevated;
  late final Color bgHover;

  late final Color accentPrimary;
  late final Color accentGlow;
  late final Color textPrimary;
  late final Color textSecondary;
  late final Color textMuted;
  late final Color textOnAccent;

  late final Color borderSubtle;
  late final Color borderColor;
  late final Color borderHover;
  late final Color borderAccent;

  late final Color bubbleAssistant;
  late final Color bubbleUser;
  late final Color bubbleUserBorder;
  late final Color actionAssistant;
  late final Color actionUser;

  late final Color success;
  late final Color warning;
  late final Color danger;

  AiThemeTokens({required this.bgBase, required this.accentBase})
      : isLight = _relativeLuminance(bgBase) > 0.45 {
    mixTarget = isLight ? Colors.black : Colors.white;
    bgPrimary = bgBase;
    bgSecondary = _mix(bgBase, mixTarget, 0.05);
    bgTertiary = _mix(bgBase, mixTarget, 0.10);
    bgElevated = _mix(bgBase, mixTarget, 0.14);
    bgHover = _mix(bgBase, mixTarget, 0.18);

    accentPrimary = accentBase;
    accentGlow = accentBase.withValues(alpha: 0.15);

    textPrimary = isLight ? const Color(0xFF24272B) : const Color(0xFFDEDAD2);
    textSecondary = _mix(textPrimary, bgBase, 0.32);
    textMuted = _mix(textPrimary, bgBase, 0.50);
    textOnAccent = _relativeLuminance(accentBase) > 0.42
        ? const Color(0xFF111418)
        : Colors.white;

    borderSubtle = _mix(bgBase, mixTarget, 0.10);
    borderColor = _mix(bgBase, mixTarget, 0.16);
    borderHover = _mix(bgBase, mixTarget, 0.26);
    borderAccent = accentBase.withValues(alpha: 0.42);

    bubbleAssistant = _mix(bgBase, mixTarget, 0.04);
    bubbleUser = _mix(bgTertiary, accentBase, 0.20);
    bubbleUserBorder = _mix(borderColor, accentBase, 0.38);

    actionAssistant = _mix(textPrimary, bgBase, 0.42);
    actionUser = _mix(textPrimary, bgBase, 0.38);

    success = isLight ? const Color(0xFF2E7D5B) : const Color(0xFF4E9F76);
    warning = isLight ? const Color(0xFFB7791F) : const Color(0xFFD4943A);
    danger = isLight ? const Color(0xFFB83B3B) : const Color(0xFFC95B5B);
  }

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

  static double _relativeLuminance(Color c) {
    double ch(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  static const Color darkDefaultBg = Color(0xFF0E1013);
  static const Color darkDefaultAccent = Color(0xFF5E9E8B);
  static const Color lightDefaultBg = Color(0xFFF6F7F8);
  static const Color lightDefaultAccent = Color(0xFF2F6F5E);

  static const List<CuratedPalette> curatedPalettes = [
    CuratedPalette('Obsidian & Verdigris (Default)', Color(0xFF5E9E8B), Color(0xFF0E1013), false),
    CuratedPalette('Slate & Nord Blue', Color(0xFF6488A8), Color(0xFF0F1318), false),
    CuratedPalette('Warm Peat & Amber', Color(0xFFC88A4B), Color(0xFF141210), false),
    CuratedPalette('Deep Forest & Moss', Color(0xFF689D6A), Color(0xFF101412), false),
    CuratedPalette('Crimson Ink & Rose', Color(0xFFB86B77), Color(0xFF141012), false),
    CuratedPalette('Alabaster & Deep Pine (Light)', Color(0xFF2F6F5E), Color(0xFFF6F7F8), true),
  ];

  static String toHex(Color c) =>
      '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  static Color? tryParseHex(String raw) {
    final clean = raw.trim().replaceFirst('#', '');
    if (RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(clean)) {
      return Color(int.parse('FF$clean', radix: 16));
    }
    return null;
  }
}

class CuratedPalette {
  final String name;
  final Color accent;
  final Color bg;
  final bool isLight;
  const CuratedPalette(this.name, this.accent, this.bg, this.isLight);
}
