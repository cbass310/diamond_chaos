import 'package:material_ui/material_ui.dart';

/// Clamps HUD overlay content inside a centered `16:9` broadcast safe area
/// (`AspectRatio(aspectRatio: 16 / 9)`) with generous edge padding so the
/// Scorebug, Pitch Meter, and overlays never clip off ultrawide monitors.
class HudSafeFrame extends StatelessWidget {
  const HudSafeFrame({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    this.frameKey,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Key? frameKey;

  /// Broadcast 16:9 viewport ratio.
  static const double aspectRatio = 16.0 / 9.0;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: AspectRatio(
          key: frameKey,
          aspectRatio: aspectRatio,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
