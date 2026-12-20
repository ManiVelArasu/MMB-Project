import 'package:flutter/material.dart';
import 'package:mmb_app/network/provider/custom_theme_provider.dart';
import 'package:provider/provider.dart';

/// Dark / light colours for the AI screens.
///
/// Use on a State class:
///   class _MyState extends State<My> with AiThemeColors<My> { ... }
/// and call `syncTheme();` as the first line of `build`.
mixin AiThemeColors<T extends StatefulWidget> on State<T> {
  bool dk = false;

  /// Call at the start of build (rebuilds the screen when the theme changes).
  void syncTheme() {
    dk = context.watch<CustomThemeProvider>().isDarkMode;
  }

  // page / surfaces
  Color get dkBg => dk ? const Color(0xFF121212) : Colors.white;
  Color get dkSurface => dk ? const Color(0xFF1E1E1E) : Colors.white;
  Color get dkChipOn => dk ? const Color(0xFF3A3A3A) : Colors.white;

  // text / icons
  Color get dkBlack => dk ? Colors.white : Colors.black;
  Color get dkB87 => dk ? Colors.white : Colors.black87;
  Color get dkB54 => dk ? Colors.white70 : Colors.black54;
  Color get dkB45 => dk ? Colors.white54 : Colors.black45;
  Color get dkB38 => dk ? Colors.white38 : Colors.black38;
  Color get dkB26 => dk ? Colors.white30 : Colors.black26;

  // grey fields, dividers
  Color dkF(Color light) => dk ? const Color(0xFF2A2A2A) : light;
  Color dkLine(Color light) => dk ? const Color(0xFF3A3A3A) : light;

  // pink (brand tinted) fills and borders
  Color dkPinkFill(Color light) => dk ? const Color(0xFF3A2224) : light;
  Color dkPinkLine(Color light) => dk ? const Color(0xFF5A3236) : light;
}
