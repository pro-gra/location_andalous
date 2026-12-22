import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'firebase_options.dart';

const _enableFirebaseAppCheck = bool.fromEnvironment(
  'ENABLE_FIREBASE_APP_CHECK',
  defaultValue: false,
);
const _webRecaptchaSiteKey = String.fromEnvironment(
  'FIREBASE_APPCHECK_RECAPTCHA_SITE_KEY',
);

Future<void> _activateFirebaseAppCheck() async {
  if (!_enableFirebaseAppCheck) return;

  if (kIsWeb) {
    if (_webRecaptchaSiteKey.isEmpty) {
      throw StateError(
        'FIREBASE_APPCHECK_RECAPTCHA_SITE_KEY is required when App Check is enabled on Web.',
      );
    }
    await FirebaseAppCheck.instance.activate(
      providerWeb: kDebugMode
          ? WebDebugProvider()
          : ReCaptchaV3Provider(_webRecaptchaSiteKey),
    );
    return;
  }

  if (defaultTargetPlatform == TargetPlatform.android) {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
    );
  } else if (defaultTargetPlatform == TargetPlatform.iOS) {
    await FirebaseAppCheck.instance.activate(
      providerApple: kDebugMode
          ? const AppleDebugProvider()
          : const AppleAppAttestWithDeviceCheckFallbackProvider(),
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // App Check must be initialized before any Firebase product is used.
  // It stays opt-in until the Firebase Console registrations are complete.
  await _activateFirebaseAppCheck();

  runApp(const ProviderScope(child: AndalousApp()));
}
