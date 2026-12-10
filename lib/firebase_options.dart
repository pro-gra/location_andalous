import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Replace this bootstrap file by running:
/// flutterfire configure --project=location-andalous
///
/// The generated Firebase options are public app configuration, not service
/// account credentials. Never place private service-account keys in Flutter.
abstract final class DefaultFirebaseOptions {
  static const projectId = 'location-andalous';

  static const web = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_APP_ID'),
    messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
    projectId: projectId,
    authDomain: 'location-andalous.firebaseapp.com',
    storageBucket: 'location-andalous.firebasestorage.app',
  );

  static const android = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_ANDROID_APP_ID'),
    messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
    projectId: projectId,
    storageBucket: 'location-andalous.firebasestorage.app',
  );

  static const ios = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_IOS_APP_ID'),
    messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
    projectId: projectId,
    storageBucket: 'location-andalous.firebasestorage.app',
    iosBundleId: 'com.locationandalous',
  );

  static bool get isConfigured {
    final options = currentPlatform;
    return options.apiKey.isNotEmpty && options.appId.isNotEmpty;
  }

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      TargetPlatform.iOS => ios,
      _ => web,
    };
  }
}
