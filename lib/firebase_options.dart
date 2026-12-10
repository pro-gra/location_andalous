import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Firebase public app configuration for AUTO LOCATION ANDALOUSS.
/// Android/iOS app IDs should be generated with FlutterFire before building
/// those platforms. The Web configuration below matches the registered Web app.
abstract final class DefaultFirebaseOptions {
  static const projectId = 'locationandalous';
  static const messagingSenderId = '37939717205';
  static const storageBucket = 'locationandalous.firebasestorage.app';

  static const web = FirebaseOptions(
    apiKey: 'AIzaSyCVGwFao23pmGglTbzkmco1tgoNeK4veww',
    appId: '1:37939717205:web:fcf735e098795b003ca0dc',
    messagingSenderId: messagingSenderId,
    projectId: projectId,
    authDomain: 'locationandalous.firebaseapp.com',
    storageBucket: storageBucket,
    measurementId: 'G-576WG94ZPX',
  );

  // Generate the native app configurations with:
  // flutterfire configure --project=locationandalous --platforms=android,ios
  static const android = FirebaseOptions(
    apiKey: 'AIzaSyCVGwFao23pmGglTbzkmco1tgoNeK4veww',
    appId: String.fromEnvironment('FIREBASE_ANDROID_APP_ID'),
    messagingSenderId: messagingSenderId,
    projectId: projectId,
    storageBucket: storageBucket,
  );

  static const ios = FirebaseOptions(
    apiKey: 'AIzaSyCVGwFao23pmGglTbzkmco1tgoNeK4veww',
    appId: String.fromEnvironment('FIREBASE_IOS_APP_ID'),
    messagingSenderId: messagingSenderId,
    projectId: projectId,
    storageBucket: storageBucket,
    iosBundleId: 'com.locationandalous',
  );

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      TargetPlatform.iOS => ios,
      _ => web,
    };
  }
}
