import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ads_initializer.dart';
import 'ads_unit_ids.dart';
import 'app_open_ad_store.dart';
import 'full_screen_ad_gate.dart';

class AppOpenAdsService {
  AppOpenAdsService._();

  static final AppOpenAdsService instance = AppOpenAdsService._();

  static const _maxCacheAge = Duration(hours: 4);

  final AppOpenAdStore _store = AppOpenAdStore();
  final Object _gateOwner = Object();

  AppOpenAd? _ad;
  DateTime? _loadedAt;
  bool _isShowing = false;
  bool _showAttemptInProgress = false;
  bool _isDisposed = false;
  Future<bool>? _loadFuture;

  bool get isReady => !_isDisposed && _validAd != null;

  Future<void> registerSession() => _store.registerSession();

  Future<bool> canShow() => _store.canShow();

  Future<bool> load() {
    if (_isDisposed || !AdsInitializer.isInitialized) {
      return Future<bool>.value(false);
    }
    if (_validAd != null) return Future<bool>.value(true);

    final inProgress = _loadFuture;
    if (inProgress != null) return inProgress;

    final adUnitId = AdsUnitIds.appOpen;
    if (adUnitId == null) return Future<bool>.value(false);

    final completer = Completer<bool>();
    final loadFuture = completer.future;
    _loadFuture = loadFuture;

    void complete(bool loaded) {
      if (identical(_loadFuture, loadFuture)) {
        _loadFuture = null;
      }
      if (!completer.isCompleted) completer.complete(loaded);
    }

    AppOpenAd.load(
      adUnitId: adUnitId,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          if (_isDisposed) {
            ad.dispose();
            complete(false);
            return;
          }
          _ad = ad;
          _loadedAt = DateTime.now();
          debugPrint('App open ad loaded');
          complete(true);
        },
        onAdFailedToLoad: (error) {
          _disposeAd();
          debugPrint('App open ad failed: $error');
          complete(false);
        },
      ),
    ).catchError((Object error, StackTrace stackTrace) {
      _disposeAd();
      debugPrint('App open ad load error: $error');
      debugPrintStack(stackTrace: stackTrace);
      complete(false);
    });

    return loadFuture;
  }

  Future<bool> showIfEligible() async {
    if (_isDisposed ||
        _showAttemptInProgress ||
        _isShowing ||
        _validAd == null) {
      return false;
    }

    _showAttemptInProgress = true;
    try {
      if (!await _store.canShow()) return false;

      final ad = _validAd;
      if (ad == null || !FullScreenAdGate.instance.tryAcquire(_gateOwner)) {
        return false;
      }

      _ad = null;
      _loadedAt = null;
      _isShowing = true;
      var markedShown = false;

      ad.fullScreenContentCallback = FullScreenContentCallback(
        onAdShowedFullScreenContent: (ad) {
          if (!markedShown) {
            markedShown = true;
            unawaited(_store.markShown());
          }
          debugPrint('App open ad showed');
        },
        onAdDismissedFullScreenContent: (ad) {
          ad.dispose();
          _finishShowing();
        },
        onAdFailedToShowFullScreenContent: (ad, error) {
          debugPrint('App open ad show failed: $error');
          ad.dispose();
          _finishShowing();
        },
      );

      try {
        await ad.show();
        return true;
      } catch (error, stackTrace) {
        debugPrint('App open ad show error: $error');
        debugPrintStack(stackTrace: stackTrace);
        ad.dispose();
        _finishShowing();
        return false;
      }
    } finally {
      _showAttemptInProgress = false;
    }
  }

  AppOpenAd? get _validAd {
    final ad = _ad;
    final loadedAt = _loadedAt;
    if (ad == null || loadedAt == null) return null;
    if (DateTime.now().difference(loadedAt) < _maxCacheAge) return ad;
    _disposeAd();
    return null;
  }

  void _finishShowing() {
    if (!_isShowing) return;
    _isShowing = false;
    FullScreenAdGate.instance.release(_gateOwner);
    if (!_isDisposed) {
      unawaited(load());
    }
  }

  void _disposeAd() {
    _ad?.dispose();
    _ad = null;
    _loadedAt = null;
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _disposeAd();
  }
}
