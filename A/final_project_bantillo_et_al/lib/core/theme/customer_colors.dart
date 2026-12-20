// Colors of the customer-side Figma design ("App Dev Rental App").
//
// Kept apart from AppColors / AppTheme on purpose: those are owned by the
// team lead, so the customer screens use these directly instead.

import 'package:flutter/material.dart';

/// Customer-side design colors, taken from the Figma frames.
abstract final class CustomerColors {
  /// Red header band (app bars, sign-in backdrop).
  static const Color header = Color(0xFF780E0F);

  /// Brand red: titles, prices, active tab.
  static const Color brand = Color(0xFF810002);

  /// Primary button fill.
  static const Color button = Color(0xFF6D071B);

  /// Launch screen title.
  static const Color launchTitle = Color(0xFF840404);

  /// Muted body text and field labels.
  static const Color textMuted = Color(0xFF4E4446);

  /// Inactive bottom-bar labels and icons.
  static const Color navInactive = Color(0xFF8A8081);

  /// Bottom-bar top border and soft card borders.
  static const Color border = Color(0xFFE4DDD4);

  /// Text field fill.
  static const Color fieldFill = Color(0x3BE3E3E3);

  /// Text field border.
  static const Color fieldBorder = Color(0xC9656364);

  /// Page background behind the catalog grid.
  static const Color page = Color(0xFFF0EAEA);

  /// Orange accent (user chat bubble, reservation eyebrow).
  static const Color accent = Color(0xFFF4511E);

  /// Bold white title on the red header (My Bookings, My Profile...).
  static const TextStyle headerTitle = TextStyle(
    color: Colors.white,
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );

  /// Light cream band (reservation step header, AI notice).
  static const Color cream = Color(0xFFF8F6EF);
}
