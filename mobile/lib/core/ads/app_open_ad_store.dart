import 'package:shared_preferences/shared_preferences.dart';

import 'app_open_ad_policy.dart';

class AppOpenAdStore {
  AppOpenAdStore({
    AppOpenAdPolicy policy = const AppOpenAdPolicy(),
    DateTime Function()? now,
  }) : _policy = policy,
       _now = now ?? DateTime.now;

  static const _sessionCountKey = 'ads_app_open_session_count';
  static const _lastShownAtKey = 'ads_app_open_last_shown_at';

  final AppOpenAdPolicy _policy;
  final DateTime Function() _now;

  Future<void> registerSession() async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getInt(_sessionCountKey) ?? 0;
    await prefs.setInt(_sessionCountKey, current + 1);
  }

  Future<bool> canShow() async {
    final prefs = await SharedPreferences.getInstance();
    final lastShownMillis = prefs.getInt(_lastShownAtKey);
    return _policy.canShow(
      sessionCount: prefs.getInt(_sessionCountKey) ?? 0,
      now: _now(),
      lastShownAt: lastShownMillis == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastShownMillis),
    );
  }

  Future<void> markShown() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastShownAtKey, _now().millisecondsSinceEpoch);
  }
}
