import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:focus_up/core/ads/ads_unit_ids.dart';

import 'ads_initializer.dart';
import 'full_screen_ad_gate.dart';

class RewardedAdsService {
  RewardedAd? _ad;

  bool _isLoading = false;
  bool _isShowing = false;
  bool _isDisposed = false;
  final Object _gateOwner = Object();

  bool get isReady => !_isDisposed && _ad != null;

  void load() {
    if (_isDisposed ||
        !AdsInitializer.isInitialized ||
        _isLoading ||
        _ad != null) {
      return;
    }

    _isLoading = true;

    RewardedAd.load(
      adUnitId: AdsUnitIds.rewarded,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _isLoading = false;
          if (_isDisposed) {
            ad.dispose();
            return;
          }
          _ad = ad;

          debugPrint('Rewarded ad loaded');
        },
        onAdFailedToLoad: (error) {
          _isLoading = false;
          _ad = null;

          debugPrint('Rewarded ad failed: $error');
        },
      ),
    );
  }

  void show({
    required VoidCallback onRewardEarned,
    VoidCallback? onUnavailable,
  }) {
    if (_isDisposed) {
      onUnavailable?.call();
      return;
    }

    final ad = _ad;

    if (ad == null ||
        _isShowing ||
        !FullScreenAdGate.instance.tryAcquire(_gateOwner)) {
      load();
      onUnavailable?.call();
      return;
    }

    _ad = null;
    _isShowing = true;

    bool rewardConsumed = false;
    bool unavailableReported = false;
    bool adFinalized = false;

    void grantRewardOnce() {
      if (rewardConsumed) return;
      rewardConsumed = true;
      onRewardEarned();
    }

    void reportUnavailableOnce() {
      if (unavailableReported || rewardConsumed) return;
      unavailableReported = true;
      onUnavailable?.call();
    }

    void finalizeAd({required bool reportUnavailable}) {
      if (adFinalized) return;
      adFinalized = true;

      ad.dispose();
      _isShowing = false;
      FullScreenAdGate.instance.release(_gateOwner);

      if (!_isDisposed) {
        load();
      }
      if (reportUnavailable) {
        reportUnavailableOnce();
      }
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        finalizeAd(reportUnavailable: !rewardConsumed);
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('Rewarded show failed: $error');
        finalizeAd(reportUnavailable: true);
      },
    );

    unawaited(
      _showAd(
        ad,
        grantRewardOnce: grantRewardOnce,
        onShowError: () => finalizeAd(reportUnavailable: true),
      ),
    );
  }

  Future<void> _showAd(
    RewardedAd ad, {
    required VoidCallback grantRewardOnce,
    required VoidCallback onShowError,
  }) async {
    try {
      await ad.show(
        onUserEarnedReward: (ad, reward) {
          grantRewardOnce();
        },
      );
    } catch (error, stackTrace) {
      debugPrint('Rewarded show error: $error');
      debugPrintStack(stackTrace: stackTrace);
      onShowError();
    }
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _ad?.dispose();
    _ad = null;
  }
}
