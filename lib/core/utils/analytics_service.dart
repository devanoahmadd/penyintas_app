import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';

class AnalyticsService {
  const AnalyticsService(this._analytics);
  final FirebaseAnalytics _analytics;

  Future<void> logTransactionAdded({
    required String category,
    required int amount,
  }) => _analytics.logEvent(
    name: 'transaction_added',
    parameters: {'category': category, 'amount': amount},
  );

  Future<void> logSurviveModeTriggered({
    required double remainingPct,
    required int daysLeft,
  }) => _analytics.logEvent(
    name: 'survive_mode_triggered',
    parameters: {'remaining_pct': remainingPct, 'days_left': daysLeft},
  );

  Future<void> logOnboardingCompleted() =>
      _analytics.logEvent(name: 'onboarding_completed');

  Future<void> logReportViewed({required String month}) =>
      _analytics.logEvent(name: 'report_viewed', parameters: {'month': month});

  Future<void> logSettingsChanged({String? theme, String? language}) {
    final params = <String, Object>{};
    if (theme != null) params['theme'] = theme;
    if (language != null) params['language'] = language;
    return _analytics.logEvent(name: 'settings_changed', parameters: params);
  }

  Future<void> logInsightViewed() =>
      _analytics.logEvent(name: 'insight_viewed');

  // ── A3 Bagi Tagihan (§8.2) — tanpa nama, nominal, judul. Telemetri tak
  // boleh menggagalkan alur pengguna: galat ditelan.

  Future<void> logSplitSaved({
    required String mode,
    required int participantCount,
    required String itemCountBucket,
    required bool isEdit,
  }) => _aman('split_saved', {
    'mode': mode,
    'participant_count': participantCount,
    'item_count_bucket': itemCountBucket,
    // firebase_analytics hanya menerima String/num sebagai nilai parameter.
    'is_edit': isEdit ? 1 : 0,
  });

  Future<void> logSplitShared({required String format}) =>
      _aman('split_shared', {'format': format});

  Future<void> logSplitRecorded() => _aman('split_recorded', null);

  Future<void> _aman(String name, Map<String, Object>? parameters) async {
    try {
      await _analytics.logEvent(name: name, parameters: parameters);
    } catch (_) {}
  }
}

/// Menjalankan panggilan telemetri yang TIDAK di-await pemanggil. Galat
/// sinkron maupun Future galat ditelan di sini, sehingga tak ada galat async
/// yang lolos ke zona.
void catatTelemetri(Future<void> Function() kirim) {
  try {
    unawaited(kirim().catchError((Object _) {}));
  } catch (_) {}
}
