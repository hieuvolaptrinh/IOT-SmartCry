import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'app_open_ads_service.dart';

class AdsLifecycleCoordinator extends StatefulWidget {
  const AdsLifecycleCoordinator({
    super.key,
    required this.enabled,
    required this.child,
  });

  final bool enabled;
  final Widget child;

  @override
  State<AdsLifecycleCoordinator> createState() =>
      _AdsLifecycleCoordinatorState();
}

class _AdsLifecycleCoordinatorState extends State<AdsLifecycleCoordinator> {
  StreamSubscription<AppState>? _appStateSubscription;
  bool _wasBackgrounded = false;

  @override
  void initState() {
    super.initState();
    if (!widget.enabled) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_showOrLoadAppOpenAd());
    });
    unawaited(_startListening());
  }

  Future<void> _startListening() async {
    try {
      await AppStateEventNotifier.startListening();
      if (!mounted) return;
      _appStateSubscription = AppStateEventNotifier.appStateStream.listen(
        _onAppStateChanged,
      );
    } catch (error, stackTrace) {
      debugPrint('Ads lifecycle listener error: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  void _onAppStateChanged(AppState state) {
    if (state == AppState.background) {
      _wasBackgrounded = true;
      return;
    }

    if (!_wasBackgrounded) return;
    _wasBackgrounded = false;
    unawaited(_showOrLoadAppOpenAd());
  }

  Future<void> _showOrLoadAppOpenAd() async {
    final service = AppOpenAdsService.instance;
    final shown = await service.showIfEligible();
    if (!shown) {
      await service.load();
    }
  }

  @override
  void dispose() {
    unawaited(_appStateSubscription?.cancel());
    if (widget.enabled) {
      unawaited(AppStateEventNotifier.stopListening());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
