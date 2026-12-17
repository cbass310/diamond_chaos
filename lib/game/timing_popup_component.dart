import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:flame/components.dart';

import 'field_projection.dart';

/// Instant floating arcade swing-timing popup (`EARLY` / `PERFECT` / `LATE`)
/// displayed directly beside home plate on every swing.
class TimingPopupComponent extends Component {
  TimingPopupComponent({
    required this.projection,
    this.handedness = BatterHandedness.right,
    super.priority = 28,
  });

  final FieldProjection projection;
  final BatterHandedness handedness;

  static const double _lifetimeSec = 1.15;

  String? _headline;
  String? _subline;
  ui.Color _accentColor = const ui.Color(0xFFFFFFFF);
  double _elapsed = 0.0;
  bool _active = false;

  bool get isActive => _active;
  String? get headline => _headline;

  /// Spawns a fresh floating timing popup next to home plate.
  void show({
    required String label,
    String? detail,
    required ui.Color accentColor,
  }) {
    _headline = label;
    _subline = detail;
    _accentColor = accentColor;
    _elapsed = 0.0;
    _active = true;
  }

  /// Clears any active popup immediately.
  void clear() {
    _active = false;
    _headline = null;
    _subline = null;
    _elapsed = 0.0;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!_active) {
      return;
    }
    _elapsed += dt;
    if (_elapsed >= _lifetimeSec) {
      clear();
    }
  }

  @override
  void render(ui.Canvas canvas) {
    if (!_active || _headline == null) {
      return;
    }

    final t = (_elapsed / _lifetimeSec).clamp(0.0, 1.0);
    // Punchy arcade pop-in followed by gentle float-up and clean fade-out.
    final popScale = t < 0.14
        ? (0.65 + (t / 0.14) * 0.45)
        : (t < 0.24 ? (1.10 - ((t - 0.14) / 0.10) * 0.10) : 1.0);
    final alpha = t > 0.72 ? (1.0 - (t - 0.72) / 0.28).clamp(0.0, 1.0) : 1.0;
    final floatUpPx = t * 34.0;

    // Place opposite the batter's box so the callout sits cleanly next to home plate.
    final sideSign = handedness == BatterHandedness.right ? 1.0 : -1.0;
    final anchor = projection.projectOffset(sideSign * 1.95, 0.0, 2.75);
    final vp = projection.viewportSize;
    final cx = anchor.dx.clamp(92.0, math.max(92.0, vp.x - 92.0)).toDouble();
    final cy = (anchor.dy - floatUpPx)
        .clamp(48.0, math.max(48.0, vp.y - 68.0))
        .toDouble();

    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(popScale);

    final mainBuilder = ui.ParagraphBuilder(
      ui.ParagraphStyle(textAlign: ui.TextAlign.center),
    )
      ..pushStyle(
        ui.TextStyle(
          color: ui.Color.from(
            alpha: alpha,
            red: _accentColor.r,
            green: _accentColor.g,
            blue: _accentColor.b,
          ),
          fontSize: 18.0,
          fontWeight: ui.FontWeight.w900,
          letterSpacing: 1.2,
        ),
      )
      ..addText(_headline!);
    final mainPara = mainBuilder.build()
      ..layout(const ui.ParagraphConstraints(width: 150));

    ui.Paragraph? subPara;
    if (_subline != null && _subline!.isNotEmpty) {
      final subBuilder = ui.ParagraphBuilder(
        ui.ParagraphStyle(textAlign: ui.TextAlign.center),
      )
        ..pushStyle(
          ui.TextStyle(
            color: ui.Color.from(alpha: alpha * 0.92, red: 0.93, green: 0.96, blue: 1.0),
            fontSize: 10.5,
            fontWeight: ui.FontWeight.w800,
            letterSpacing: 0.6,
          ),
        )
        ..addText(_subline!);
      subPara = subBuilder.build()
        ..layout(const ui.ParagraphConstraints(width: 150));
    }

    final boxW = math.max(
      92.0,
      math.max(mainPara.maxIntrinsicWidth, subPara?.maxIntrinsicWidth ?? 0.0) +
          20.0,
    );
    final boxH = mainPara.height + (subPara != null ? subPara.height + 2.0 : 0.0) + 12.0;
    final pillRect = ui.RRect.fromRectAndRadius(
      ui.Rect.fromCenter(center: ui.Offset.zero, width: boxW, height: boxH),
      const ui.Radius.circular(7),
    );

    canvas.drawRRect(
      pillRect,
      ui.Paint()
        ..color = ui.Color.from(alpha: alpha * 0.88, red: 0.04, green: 0.08, blue: 0.14),
    );
    canvas.drawRRect(
      pillRect,
      ui.Paint()
        ..color = ui.Color.from(
          alpha: alpha,
          red: _accentColor.r,
          green: _accentColor.g,
          blue: _accentColor.b,
        )
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    final topY = -boxH * 0.5 + 6.0;
    canvas.drawParagraph(mainPara, ui.Offset(-mainPara.width * 0.5, topY));
    if (subPara != null) {
      canvas.drawParagraph(
        subPara,
        ui.Offset(-subPara.width * 0.5, topY + mainPara.height + 1.0),
      );
    }

    canvas.restore();
  }
}
