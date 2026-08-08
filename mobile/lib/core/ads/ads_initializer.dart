import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:focus_up/core/ads/ads_consent_manager.dart';

class AdsInitializer {
  AdsInitializer._();

  static bool _initialized = false;

  static bool get isInitialized => _initialized;

  static Future<bool> initialize() async {
    if (_initialized) {
      return true;
    }

    if (!_isMobilePlatform) {
      return false;
    }

    try {
      final canRequestAds = await AdsConsentManager.instance.gatherConsent();

      if (!canRequestAds) {
        return false;
      }

      await MobileAds.instance.initialize();
      _initialized = true;
      return true;
    } catch (error, stackTrace) {
      debugPrint('Ads init error: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  static bool get _isMobilePlatform {
    if (kIsWeb) {
      return false;
    }

    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }
}
