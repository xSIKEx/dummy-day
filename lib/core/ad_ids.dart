import 'dart:io' show Platform;

/// AdMob IDs. These are Google's public TEST ids, which always serve test ads and never pay.
/// Before release: create an app and a "Rewarded" ad unit in AdMob, then put the real ids here
/// and in android/app/src/main/AndroidManifest.xml (APPLICATION_ID). Never tap your own live ads.
class AdIds {
  static String get rewarded => Platform.isIOS ? 'ca-app-pub-3940256099942544/1712485313' : 'ca-app-pub-3940256099942544/5224354917';
}
