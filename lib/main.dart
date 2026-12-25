import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game/game.dart';
import 'game/services.dart';
import 'ui/game_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(BristleApp(await Game.create(GameServices())));
}

class BristleApp extends StatelessWidget {
  const BristleApp(this.game, {super.key});
  final Game game;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'BRISTLE: The Painter Brush',
    debugShowCheckedModeBanner: false,
    // The layout is sized to the frame, so system text scaling would only
    // break it.
    builder: (context, child) => MediaQuery.withNoTextScaling(child: child!),
    home: GamePage(game),
  );
}
