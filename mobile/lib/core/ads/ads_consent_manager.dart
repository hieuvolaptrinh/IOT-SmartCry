// xin consent quản cáo (vì nếu app được người âu mỹ xài thì phải xin consent bằng UMP)

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdsConsentManager {
  AdsConsentManager._();

  static final AdsConsentManager instance = AdsConsentManager._();

  Future<bool> gatherConsent() {
    final completer = Completer<bool>();

    void complete(bool value) {
      if (!completer.isCompleted) {
        completer.complete(value);
      }
    }

    final parameters = ConsentRequestParameters(tagForUnderAgeOfConsent: false);

    ConsentInformation.instance.requestConsentInfoUpdate(
      parameters,
      () {
        ConsentForm.loadAndShowConsentFormIfRequired((
          FormError? formError,
        ) async {
          if (formError != null) {
            debugPrint(
              'Consent form error: '
              '${formError.errorCode} ${formError.message}',
            );
          }

          final canRequestAds = await ConsentInformation.instance
              .canRequestAds();

          complete(canRequestAds);
        });
      },
      (FormError error) async {
        debugPrint(
          'Consent update error: '
          '${error.errorCode} ${error.message}',
        );

        final canRequestAds = await ConsentInformation.instance.canRequestAds();

        complete(canRequestAds);
      },
    );

    return completer.future;
  }

  Future<bool> isPrivacyOptionsRequired() async {
    final status = await ConsentInformation.instance
        .getPrivacyOptionsRequirementStatus();

    return status == PrivacyOptionsRequirementStatus.required;
  }

  void showPrivacyOptions() {
    ConsentForm.showPrivacyOptionsForm((FormError? error) {
      if (error != null) {
        debugPrint(
          'Privacy options error: '
          '${error.errorCode} ${error.message}',
        );
      }
    });
  }
}
