import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class AdsUnitIds {
  AdsUnitIds._();

  static bool get useTestAds => kDebugMode;

  static String get bannerHome {
    if (useTestAds) {
      return _testBannerId;
    }

    return _requiredEnv('ADMOB_BANNER_HOME_ID');
  }

  static String get rewardedOverviewAnalysis {
    if (useTestAds) {
      return _testRewardedId;
    }

    return _requiredEnv('ADMOB_REWARDED_OVERVIEW_ANALYSIS_ID');
  }

  static String get interstitialReturnApp {
    if (useTestAds) {
      return _testInterstitialId;
    }

    return _requiredEnv('ADMOB_INTERSTITIAL_RETURN_APP_ID');
  }

  static String? get appOpen {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }

    if (useTestAds) {
      return _testAppOpenId;
    }

    return _optionalEnv('ADMOB_APP_OPEN_ID');
  }

  static String get banner => bannerHome;

  static String get rewarded => rewardedOverviewAnalysis;

  static String get interstitial => interstitialReturnApp;

  static const _testAppOpenId = 'ca-app-pub-3940256099942544/9257395921';

  static String get _testBannerId {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'ca-app-pub-3940256099942544/9214589741';
      case TargetPlatform.iOS:
        return 'ca-app-pub-3940256099942544/2435281174';
      default:
        return 'unused';
    }
  }

  static String get _testRewardedId {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'ca-app-pub-3940256099942544/5224354917';
      case TargetPlatform.iOS:
        return 'ca-app-pub-3940256099942544/1712485313';
      default:
        return 'unused';
    }
  }

  static String get _testInterstitialId {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'ca-app-pub-3940256099942544/1033173712';
      case TargetPlatform.iOS:
        return 'ca-app-pub-3940256099942544/4411468910';
      default:
        return 'unused';
    }
  }

  static String _requiredEnv(String key) {
    final value = dotenv.env[key]?.trim();
    if (value == null || value.isEmpty) {
      throw StateError('Missing required env: $key');
    }
    return value;
  }

  static String? _optionalEnv(String key) {
    final value = dotenv.env[key]?.trim();
    if (value == null || value.isEmpty) {
      debugPrint('Ads disabled: missing optional env $key');
      return null;
    }
    return value;
  }
}
