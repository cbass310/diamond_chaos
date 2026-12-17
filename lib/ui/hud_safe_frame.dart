import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Clamps HUD overlay content inside a centered 16:9 broadcast safe area with
/// consistent edge padding so panels never clip on standard viewports or drift
/// into far corners on ultrawide monitors (`21:9`, `32:9`).
class HudSafeFrame extends StatelessWidget {
  const HudSafeFrame({
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.frameKey,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Key? frameKey;

  /// Maximum broadcast HUD aspect ratio (`16:9`).
  static const double maxAspectRatio = 16.0 / 9.0;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxW = constraints.maxWidth;
          final maxH = constraints.maxHeight;
          final clampedW = maxH > 0
              ? math.min(maxW, maxH * maxAspectRatio)
              : maxW;

          return Center(
            child: SizedBox(
              key: frameKey,
              width: clampedW,
              height: maxH,
              child: Padding(padding: padding, child: child),
            ),
          );
        },
      ),
    );
  }
}
