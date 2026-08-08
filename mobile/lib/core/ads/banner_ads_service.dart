import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ads_initializer.dart';
import 'ads_unit_ids.dart';

class BannerAdsService {
  const BannerAdsService._();

  static BannerAd? createHomeBanner({
    required BannerAdListener listener,
    AdSize size = AdSize.banner,
  }) {
    if (!AdsInitializer.isInitialized) {
      debugPrint('Banner skipped: ads are not initialized');
      return null;
    }

    return BannerAd(
      adUnitId: AdsUnitIds.bannerHome,
      size: size,
      request: const AdRequest(),
      listener: listener,
    );
  }
}
