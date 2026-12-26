import 'package:flutter/material.dart';

/// Spacing on a 4-point grid.
abstract final class AppSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  /// Horizontal padding of every screen.
  static const double screen = 20;
}

/// The only corner radii in the app.
abstract final class AppRadius {
  /// Inputs, chips, small controls.
  static const double sm = 8;

  /// Cards, panels, buttons.
  static const double md = 12;

  /// The hero card, sheets and dialogs.
  static const double lg = 18;

  static const double pill = 999;
}

/// Every colour the interface uses that is not user data (category colours are chosen by
/// the user and stay as they are). Light and dark are defined side by side here so a screen
/// never needs an `isDark ? a : b` of its own.
@immutable
class AureliTokens extends ThemeExtension<AureliTokens> {
  const AureliTokens({
    required this.canvas,
    required this.panel,
    required this.hairline,
    required this.inputFill,
    required this.ink,
    required this.inkSecondary,
    required this.inkMuted,
    required this.inkFaint,
    required this.inkInverse,
    required this.brand,
    required this.emerald,
    required this.coral,
    required this.amber,
    required this.cobalt,
    required this.scrim,
    required this.shadow,
  });

  /// Screen background.
  final Color canvas;

  /// Solid surface for data: lists, rows, charts.
  final Color panel;

  /// 1 px borders and dividers.
  final Color hairline;
  final Color inputFill;


  /// Text and icons. [inkMuted] meets 4.5:1 on [canvas] and [panel]; [inkFaint] is for
  /// disabled or decorative marks only.
  final Color ink;
  final Color inkSecondary;
  final Color inkMuted;
  final Color inkFaint;

  /// Text on a filled [ink] surface (snack bars).
  final Color inkInverse;

  /// Fill of primary buttons (always paired with white text).
  final Color brand;

  /// Income, "under plan", positive; as text or graphics on [canvas] / [panel].
  final Color emerald;

  /// Expenses, "over the limit", destructive.
  final Color coral;

  /// "Nearing the limit".
  final Color amber;

  /// Neutral information, links, second chart colour.
  final Color cobalt;

  final Color scrim;
  final Color shadow;

  static const AureliTokens light = AureliTokens(
    canvas: Color(0xFFF6F7F3),
    panel: Color(0xFFFFFFFF),
    hairline: Color(0xFFDFE4DF),
    inputFill: Color(0xFFECF0EB),
    ink: Color(0xFF152421),
    inkSecondary: Color(0xFF415652),
    inkMuted: Color(0xFF5C6B67),
    inkFaint: Color(0xFF94A39E),
    inkInverse: Color(0xFFF6F7F3),
    brand: Color(0xFF006A57),
    emerald: Color(0xFF006A57),
    coral: Color(0xFFB43630),
    amber: Color(0xFF86520D),
    cobalt: Color(0xFF2B5D85),
    scrim: Color(0x66152421),
    shadow: Color(0x08152421),
  );

  static const AureliTokens dark = AureliTokens(
    canvas: Color(0xFF101819),
    panel: Color(0xFF192425),
    hairline: Color(0xFF2A3939),
    inputFill: Color(0xFF223031),
    ink: Color(0xFFF1F5EF),
    inkSecondary: Color(0xFFB6C6C1),
    inkMuted: Color(0xFF96A9A4),
    inkFaint: Color(0xFF647A74),
    inkInverse: Color(0xFF101819),
    brand: Color(0xFF08725F),
    emerald: Color(0xFF79DCB5),
    coral: Color(0xFFFF9283),
    amber: Color(0xFFF1BD72),
    cobalt: Color(0xFF94BEDB),
    scrim: Color(0x99000000),
    shadow: Color(0x00000000),
  );

  /// Tinted background for a status chip or icon well, in the given accent.
  Color soft(Color accent, {Brightness brightness = Brightness.light}) =>
      accent.withValues(alpha: brightness == Brightness.dark ? 0.13 : 0.09);

  @override
  AureliTokens copyWith({
    Color? canvas,
    Color? panel,
    Color? hairline,
    Color? inputFill,
    Color? ink,
    Color? inkSecondary,
    Color? inkMuted,
    Color? inkFaint,
    Color? inkInverse,
    Color? brand,
    Color? emerald,
    Color? coral,
    Color? amber,
    Color? cobalt,
    Color? scrim,
    Color? shadow,
  }) {
    return AureliTokens(
      canvas: canvas ?? this.canvas,
      panel: panel ?? this.panel,
      hairline: hairline ?? this.hairline,
      inputFill: inputFill ?? this.inputFill,
      ink: ink ?? this.ink,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkMuted: inkMuted ?? this.inkMuted,
      inkFaint: inkFaint ?? this.inkFaint,
      inkInverse: inkInverse ?? this.inkInverse,
      brand: brand ?? this.brand,
      emerald: emerald ?? this.emerald,
      coral: coral ?? this.coral,
      amber: amber ?? this.amber,
      cobalt: cobalt ?? this.cobalt,
      scrim: scrim ?? this.scrim,
      shadow: shadow ?? this.shadow,
    );
  }

  @override
  AureliTokens lerp(ThemeExtension<AureliTokens>? other, double t) {
    if (other is! AureliTokens) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AureliTokens(
      canvas: l(canvas, other.canvas),
      panel: l(panel, other.panel),
      hairline: l(hairline, other.hairline),
      inputFill: l(inputFill, other.inputFill),
      ink: l(ink, other.ink),
      inkSecondary: l(inkSecondary, other.inkSecondary),
      inkMuted: l(inkMuted, other.inkMuted),
      inkFaint: l(inkFaint, other.inkFaint),
      inkInverse: l(inkInverse, other.inkInverse),
      brand: l(brand, other.brand),
      emerald: l(emerald, other.emerald),
      coral: l(coral, other.coral),
      amber: l(amber, other.amber),
      cobalt: l(cobalt, other.cobalt),
      scrim: l(scrim, other.scrim),
      shadow: l(shadow, other.shadow),
    );
  }
}
