import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:focus_up/core/ads/ads_unit_ids.dart';

import 'ads_initializer.dart';
import 'full_screen_ad_gate.dart';
import 'interstitial_frequency_counter.dart';

class InterstitialAdsService {
  InterstitialAdsService._();

  static final InterstitialAdsService instance = InterstitialAdsService._();

  InterstitialAd? _ad;

  final InterstitialFrequencyCounter _frequencyCounter =
      InterstitialFrequencyCounter();
  final Object _gateOwner = Object();

  bool _isLoading = false;
  bool _isShowing = false;
  bool _isDisposed = false;

  bool get isReady => !_isDisposed && _ad != null;

  void load() {
    if (_isDisposed ||
        !AdsInitializer.isInitialized ||
        _isLoading ||
        _ad != null) {
      return;
    }

    _isLoading = true;

    InterstitialAd.load(
      adUnitId: AdsUnitIds.interstitialReturnApp,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _isLoading = false;
          if (_isDisposed) {
            ad.dispose();
            return;
          }
          _ad = ad;

          debugPrint('Interstitial loaded');
        },
        onAdFailedToLoad: (error) {
          _isLoading = false;
          _ad = null;

          debugPrint('Interstitial failed: $error');
        },
      ),
    );
  }

  void recordCompletedAction({required VoidCallback onFinished}) {
    if (_isDisposed) {
      onFinished();
      return;
    }

    if (!_frequencyCounter.recordCompletedAction()) {
      onFinished();
      return;
    }

    show(onFinished: onFinished);
  }

  void show({required VoidCallback onFinished}) {
    if (_isDisposed) {
      onFinished();
      return;
    }

    final ad = _ad;

    if (ad == null ||
        _isShowing ||
        !FullScreenAdGate.instance.tryAcquire(_gateOwner)) {
      load();
      onFinished();
      return;
    }

    _ad = null;
    _isShowing = true;

    bool callbackCalled = false;
    bool adFinalized = false;

    void finishOnce() {
      if (callbackCalled) return;

      callbackCalled = true;
      onFinished();
    }

    void finalizeAd() {
      if (adFinalized) return;
      adFinalized = true;

      ad.dispose();
      _isShowing = false;
      FullScreenAdGate.instance.release(_gateOwner);

      if (!_isDisposed) {
        load();
      }
      finishOnce();
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (ad) {
        debugPrint('Interstitial showed');
      },
      onAdDismissedFullScreenContent: (ad) {
        finalizeAd();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('Interstitial show failed: $error');
        finalizeAd();
      },
    );

    unawaited(_showAd(ad, finalizeAd));
  }

  Future<void> _showAd(InterstitialAd ad, VoidCallback finalizeAd) async {
    try {
      await ad.show();
    } catch (error, stackTrace) {
      debugPrint('Interstitial show error: $error');
      debugPrintStack(stackTrace: stackTrace);
      finalizeAd();
    }
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _ad?.dispose();
    _ad = null;
  }
}
