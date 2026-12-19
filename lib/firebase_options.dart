import 'package:firebase_core/firebase_core.dart';

/// FlutterFire CLI replaces this file when connecting a Firebase project.
/// Build-time public identifiers also support CI builds.
class DefaultFirebaseOptions {
  static const currentPlatform = FirebaseOptions(
    apiKey: String.fromEnvironment(
      'FIREBASE_API_KEY',
      defaultValue: 'AIzaSyDb1rObbbpE7cb63nxhXOzxBLrB1TBVbo8',
    ),
    appId: String.fromEnvironment(
      'FIREBASE_APP_ID',
      defaultValue: '1:838194111679:android:4f37d8349332a8e854d20a',
    ),
    messagingSenderId: String.fromEnvironment(
      'FIREBASE_SENDER_ID',
      defaultValue: '838194111679',
    ),
    projectId: String.fromEnvironment(
      'FIREBASE_PROJECT_ID',
      defaultValue: 'shelfcircle-c828f',
    ),
    storageBucket: String.fromEnvironment(
      'FIREBASE_STORAGE_BUCKET',
      defaultValue: 'shelfcircle-c828f.firebasestorage.app',
    ),
  );
}
