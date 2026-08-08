import 'package:shared_preferences/shared_preferences.dart';

class PreferenceService {
  const PreferenceService();

  static const _keyOnboardingCompleted = 'onboarding_completed';
  static const _keyShowedWelcomePopup = 'showed_welcome_popup';

  Future<bool> isOnboardingCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyOnboardingCompleted) ?? false;
  }

  Future<void> setOnboardingCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setBool(_keyOnboardingCompleted, true);
    if (!saved) {
      throw StateError('Could not save onboarding preference.');
    }
  }

  Future<bool> hasShowedWelcomePopup() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyShowedWelcomePopup) ?? false;
  }

  Future<void> setShowedWelcomePopup() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyShowedWelcomePopup, true);
  }
}
