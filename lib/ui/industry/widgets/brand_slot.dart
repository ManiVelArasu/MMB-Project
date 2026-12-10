import 'package:flutter/material.dart';

import 'brand_form.dart';

/// Values that depend on the slots of the selected frame's `content`.
class BrandSlots {
  /// Social slots unticked in the edit sheet (hidden in the frame).
  final Set<String> hidden = {};

  /// Text slots other than name / phone / email / web (eg. address).
  final Map<String, TextEditingController> extra = {};

  TextEditingController field(String key) =>
      extra.putIfAbsent(key, () => TextEditingController());

  /// All text values drawn inside the frame.
  ///
  /// [fallbackPhone] / [fallbackEmail] (the logged-in user's number / email)
  /// are used when the form field is still empty, so the frame never keeps
  /// the designer's dummy phone / email.
  Map<String, String> texts(
      BrandForm form, {
        String fallbackPhone = '',
        String fallbackEmail = '',
      }) {
    final t = <String, String>{
      ...form.slotTexts,
      'name': form.name.text.trim(),
      for (final e in extra.entries) e.key: e.value.text.trim(),
    };
    if ((t['phone'] ?? '').isEmpty && fallbackPhone.trim().isNotEmpty) {
      t['phone'] = fallbackPhone.trim();
    }
    if ((t['email'] ?? '').isEmpty && fallbackEmail.trim().isNotEmpty) {
      t['email'] = fallbackEmail.trim();
    }
    return t;
  }

  void dispose() {
    for (final c in extra.values) {
      c.dispose();
    }
  }
}