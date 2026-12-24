import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Web is not configured.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError('Unsupported platform.');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDIl8hH_Obq7HF7lfGnXYH0zfXdZtVHN6k',
    appId: '1:1065700861249:android:d423ee4d3bdec274c62dc0',
    messagingSenderId: '1065700861249',
    projectId: 'notebox-1f948',
    storageBucket: 'notebox-1f948.firebasestorage.app',
  );

  // NOTE: Add an iOS app (bundle ID: com.notebox.securty) in Firebase Console
  // and replace ios apiKey & appId below (and place GoogleService-Info.plist in ios/Runner/).
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDIl8hH_Obq7HF7lfGnXYH0zfXdZtVHN6k',
    appId: '1:1065700861249:ios:0000000000000000000000',
    messagingSenderId: '1065700861249',
    projectId: 'notebox-1f948',
    storageBucket: 'notebox-1f948.firebasestorage.app',
    iosBundleId: 'com.notebox.securty',
  );
}
