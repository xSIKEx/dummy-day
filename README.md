# Dummy Day (Flutter)

Cross-platform port (Android, iOS, Windows, macOS, Linux, web) of the Dummy Day ragdoll stress-relief sandbox.
Physics: forge2d. Rendering: CustomPainter + Ticker. Offline-first.

## Setup
1. Install Flutter >= 3.27.
2. In this folder, generate the platform folders (they are not included):
   `flutter create --project-name dummy_day --org com.example .`
3. `flutter pub get`
4. Sound effects are already in assets/sfx. To regenerate: `python3 tools/gen_sfx.py`
5. `flutter run` (pick a device), or `flutter build apk` / `ios` / `windows` / `macos` / `linux`.

## Notes
- Android: no special permissions needed. connectivity_plus adds ACCESS_NETWORK_STATE automatically.
- iOS: nothing extra. Text-to-speech voices come from the OS.
- Ads: Google AdMob rewarded ads only (no forced ads). `AdMobAdapter` in lib/core/ads.dart keeps one ad preloaded; `AdPolicy` caps them at 30 per session with a 20 s gap. In debug builds, if no ad can load, the 3 s `StubAdAdapter` stands in.
  - The ids shipped are Google's public TEST ids (always test ads, never pay). Before release, create an AdMob app and a Rewarded ad unit, then replace the ids in `lib/core/ad_ids.dart` and the `APPLICATION_ID` in `android/app/src/main/AndroidManifest.xml`. Add an `app-ads.txt` to your website and set up a consent form (UMP) for EU/UK players in the AdMob console.
  - Ad placements, all player-chosen: +1000 coins, 2x coins for 20 minutes, double daily reward, try any locked weapon for 90 s, and a KO bonus (at least 500 coins) offered for 7 s after each KO.
- Architecture: Strategy weapons (game/weapons.dart), config-driven content (core/config.dart), EventBus observers, object pools, state machine for the dummy, repositories (core/repos.dart), pure Economy (core/economy.dart).

## Status
This code was written without a Flutter SDK available, so it has NOT been compiled or run.
Run `flutter analyze` first; the most likely fixes are small API differences in forge2d, audioplayers or flutter_tts versions.
Balance gains and the grab spring in game/game.dart may need tuning on a device.
