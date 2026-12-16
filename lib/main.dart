import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/ui/game_screen.dart';
import 'package:diamond_chaos/ui/pre_game_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const DiamondChaosApp());
}

/// Root widget for Diamond Chaos.
///
/// Launches the Bitball-inspired [PreGameScreen] matchup selector by default,
/// or jumps straight into [GameScreen] when a pre-configured [game] is supplied.
class DiamondChaosApp extends StatelessWidget {
  const DiamondChaosApp({this.game, super.key});

  /// Optional pre-configured [DiamondChaosGame] instance.
  final DiamondChaosGame? game;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Diamond Chaos',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A1422),
      ),
      home: game != null ? GameScreen(game: game) : const PreGameScreen(),
    );
  }
}
