import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        return linux;
      default:
        return web;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyASj3lOGxyYCfB9CaI4Lgj1BmD8vo3nvYc',
    appId: '1:668937954295:web:c9fcc8b1e95c641f3644f2',
    messagingSenderId: '668937954295',
    projectId: 'billflow-a2592',
    authDomain: 'billflow-a2592.firebaseapp.com',
    storageBucket: 'billflow-a2592.firebasestorage.app',
    measurementId: 'G-JKTK20M782',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCnNic-Gg6aHb2Gzp9OhGuRuR6Dr_wqA7w',
    appId: '1:668937954295:android:fd4ac38f8e6b3c743644f2',
    messagingSenderId: '668937954295',
    projectId: 'billflow-a2592',
    storageBucket: 'billflow-a2592.firebasestorage.app',
  );
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBrLkLesJadZVYKDU4sK619hr4VB40Gmcg',
    appId: '1:668937954295:ios:f2b4df17673757f13644f2',
    messagingSenderId: '668937954295',
    projectId: 'billflow-a2592',
    storageBucket: 'billflow-a2592.firebasestorage.app',
    iosClientId:
        '668937954295-rjgi707lqhk17e1g1noai0bufiabf27r.apps.googleusercontent.com',
    iosBundleId: 'com.example.billflow',
  );
  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyBrLkLesJadZVYKDU4sK619hr4VB40Gmcg',
    appId: '1:668937954295:ios:f2b4df17673757f13644f2',
    messagingSenderId: '668937954295',
    projectId: 'billflow-a2592',
    storageBucket: 'billflow-a2592.firebasestorage.app',
    iosClientId:
        '668937954295-rjgi707lqhk17e1g1noai0bufiabf27r.apps.googleusercontent.com',
    iosBundleId: 'com.example.billflow',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyASj3lOGxyYCfB9CaI4Lgj1BmD8vo3nvYc',
    appId: '1:668937954295:web:592a6b1f91ee01c53644f2',
    messagingSenderId: '668937954295',
    projectId: 'billflow-a2592',
    authDomain: 'billflow-a2592.firebaseapp.com',
    storageBucket: 'billflow-a2592.firebasestorage.app',
    measurementId: 'G-JBYG8EDHY1',
  );
  static const FirebaseOptions linux = FirebaseOptions(
    apiKey: 'AIzaSyASj3lOGxyYCfB9CaI4Lgj1BmD8vo3nvYc',
    appId: '1:668937954295:web:c9fcc8b1e95c641f3644f2',
    messagingSenderId: '668937954295',
    projectId: 'billflow-a2592',
    storageBucket: 'billflow-a2592.firebasestorage.app',
  );
}
