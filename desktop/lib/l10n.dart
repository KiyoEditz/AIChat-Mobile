import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

class DesktopL10n {
  Map<String, dynamic> _data = {};
  String currentCode = 'ID';

  Future<void> load(String code) async {
    currentCode = code.toUpperCase();
    try {
      final raw = await rootBundle.loadString('assets/lang/$currentCode.json');
      _data = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      try {
        final raw = await rootBundle.loadString('assets/lang/EN.json');
        _data = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {
        _data = {};
      }
    }
  }

  String t(String dotPath, String fallback) {
    dynamic cursor = _data;
    for (final part in dotPath.split('.')) {
      if (cursor is Map<String, dynamic> && cursor.containsKey(part)) {
        cursor = cursor[part];
      } else {
        return fallback;
      }
    }
    return cursor is String ? cursor : fallback;
  }
}
