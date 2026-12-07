import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/ads.dart';
import 'core/repos.dart';
import 'core/skin.dart';
import 'game/game.dart';
import 'game/sfx.dart';
import 'ui/game_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Landscape only, full screen: the arena fills the display.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final store = Store(await SharedPreferences.getInstance());
  final sfx = Sfx(), voice = Voice();
  await sfx.init();
  await voice.init();
  voice.on = store.getJson('dd.voice') != false;
  final nav = GlobalKey<NavigatorState>();
  // Ads must never block start-up: initialise in the background.
  MobileAds.instance.initialize().ignore();
  final game = DummyGame(store: store, ads: AdFacade(AdMobAdapter(fallback: StubAdAdapter(nav))), sfx: sfx, voice: voice);
  final saved = store.getJson('dd.skin');
  skinNotifier.value = skins.firstWhere((s) => s.id == saved, orElse: () => boldSkin);
  runApp(DummyDayApp(game, nav));
}

class DummyDayApp extends StatelessWidget {
  final DummyGame game;
  final GlobalKey<NavigatorState> nav;
  const DummyDayApp(this.game, this.nav, {super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Skin>(
        valueListenable: skinNotifier,
        builder: (context, s, _) {
          // Status and navigation bars match the page colour.
          SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
            statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.light, statusBarBrightness: Brightness.dark,
            systemNavigationBarColor: s.page, systemNavigationBarIconBrightness: Brightness.light,
          ));
          return MaterialApp(
            title: 'Dummy Day',
            navigatorKey: nav,
            debugShowCheckedModeBanner: false,
            theme: ThemeData(brightness: s.dark ? Brightness.dark : Brightness.light, useMaterial3: true, scaffoldBackgroundColor: s.page, colorSchemeSeed: s.accent),
            home: GameScreen(game),
          );
        },
      );
}
