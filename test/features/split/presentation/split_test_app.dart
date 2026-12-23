import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:penyintas_app/core/l10n/app_localizations.dart';
import 'package:penyintas_app/core/theme/app_theme.dart';

/// Delegate sinkron: `AppLocalizations` dimuat SEKALI di `setUpAll` dari
/// JSON asli (pola `challenge_page_test.dart`), lalu dipakai ulang.
class SplitTestL10n extends LocalizationsDelegate<AppLocalizations> {
  const SplitTestL10n(this.l10n);
  final AppLocalizations l10n;
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<AppLocalizations> load(Locale locale) => SynchronousFuture(l10n);
  @override
  bool shouldReload(covariant SplitTestL10n old) => old.l10n != l10n;
}

Future<AppLocalizations> muatL10n([String lang = 'id']) =>
    AppLocalizations.delegate.load(Locale(lang));

const _delegates = <LocalizationsDelegate<Object>>[
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

Widget splitTestApp({
  required AppLocalizations l10n,
  required Widget home,
  bool dark = false,
}) => MaterialApp(
  theme: AppTheme.light,
  darkTheme: AppTheme.dark,
  themeMode: dark ? ThemeMode.dark : ThemeMode.light,
  locale: l10n.locale,
  supportedLocales: const [Locale('id'), Locale('en')],
  localizationsDelegates: [SplitTestL10n(l10n), ..._delegates],
  home: home,
);

Widget splitTestRouterApp({
  required AppLocalizations l10n,
  required GoRouter router,
  bool dark = false,
}) => MaterialApp.router(
  theme: AppTheme.light,
  darkTheme: AppTheme.dark,
  themeMode: dark ? ThemeMode.dark : ThemeMode.light,
  locale: l10n.locale,
  supportedLocales: const [Locale('id'), Locale('en')],
  localizationsDelegates: [SplitTestL10n(l10n), ..._delegates],
  routerConfig: router,
);

/// Layar sempit untuk test overflow (Review Focus #3).
void layarSempit(
  WidgetTester tester, {
  double lebar = 320,
  double tinggi = 640,
}) {
  tester.view.physicalSize = Size(lebar * 3, tinggi * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// V8 — rasio kontras WCAG 2.x (luminans relatif sRGB). Teks kecil wajib ≥ 4,5.
/// Diukur, bukan dikira: `warn` di `surfaceLight` = 2,31; `caution` di `cardLight` = 1,94.
double rasioKontras(Color a, Color b) {
  double kanal(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  double lum(Color w) =>
      0.2126 * kanal(w.r) + 0.7152 * kanal(w.g) + 0.0722 * kanal(w.b);
  final la = lum(a), lb = lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}
