import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';

/// Gives every screen the app's store and rebuilds dependents when it changes.
class AppScope extends InheritedNotifier<AppStore> {
  const AppScope({super.key, required AppStore store, required super.child}) : super(notifier: store);

  static AppStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// Formatting helpers (Shared/Formatting.swift).
class Format {
  static String number(int n) {
    final s = n.abs().toString();
    final b = StringBuffer(n < 0 ? '-' : '');
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  /// "63.2 %".
  static String percent(double value) {
    final p = value * 100;
    if (p > 0 && p < 0.1) return '<0.1 %';
    if (p >= 99.9 && p < 100) return '>99.9 %';
    return '${p.toStringAsFixed(1)} %';
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  /// "20 Dec 2026".
  static String date(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

  /// "1:02:03" or "12:34".
  static String duration(double seconds) {
    final s = seconds < 0 ? 0 : seconds.toInt();
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
    String two(int x) => x.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(sec)}' : '$m:${two(sec)}';
  }
}
