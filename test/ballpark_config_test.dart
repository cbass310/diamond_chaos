import 'dart:io';
import 'dart:math' as math;

import 'package:diamond_chaos/sim/ballpark_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BallparkConfig pure-Dart isolation', () {
    test('ballpark_config.dart has zero Flutter, Flame, or dart:ui imports', () {
      final file = File('lib/sim/ballpark_config.dart');
      expect(file.existsSync(), isTrue);

      final content = file.readAsStringSync();
      expect(content, isNot(contains('package:flutter')));
      expect(content, isNot(contains('package:flame')));
      expect(content, isNot(contains('dart:ui')));
    });
  });

  group('BallparkConfig enums and properties', () {
    test('supports all required MowPattern and SkylineTheme variants', () {
      expect(
        MowPattern.values,
        containsAll([
          MowPattern.verticalStripes,
          MowPattern.checkerboard,
          MowPattern.radial,
          MowPattern.diamond,
        ]),
      );
      expect(MowPattern.values, hasLength(4));

      expect(
        SkylineTheme.values,
        containsAll([
          SkylineTheme.downtown,
          SkylineTheme.warehouse,
          SkylineTheme.mountains,
          SkylineTheme.coastal,
        ]),
      );
      expect(SkylineTheme.values, hasLength(4));
    });

    test('provides sensible defaults and supports custom hex colors & dimensions', () {
      const defaults = BallparkConfig();
      expect(defaults.leftFieldDistance, equals(330.0));
      expect(defaults.centerFieldDistance, equals(405.0));
      expect(defaults.rightFieldDistance, equals(325.0));
      expect(defaults.wallHeight, equals(10.0));
      expect(defaults.mowPattern, equals(MowPattern.verticalStripes));
      expect(defaults.skylineTheme, equals(SkylineTheme.downtown));

      const custom = BallparkConfig(
        name: 'Green Monster Bay',
        leftFieldDistance: 310.0,
        centerFieldDistance: 420.0,
        rightFieldDistance: 302.0,
        wallHeight: 37.0,
        mowPattern: MowPattern.checkerboard,
        skylineTheme: SkylineTheme.coastal,
        turfPrimaryHex: 0xFF1F5E24,
        turfSecondaryHex: 0xFF2B7330,
        wallColorHex: 0xFF20543E,
      );

      expect(custom.leftFieldDistance, equals(310.0));
      expect(custom.centerFieldDistance, equals(420.0));
      expect(custom.rightFieldDistance, equals(302.0));
      expect(custom.wallHeight, equals(37.0));
      expect(custom.mowPattern, equals(MowPattern.checkerboard));
      expect(custom.skylineTheme, equals(SkylineTheme.coastal));
      expect(custom.turfPrimaryHex, equals(0xFF1F5E24));
      expect(custom.turfSecondaryHex, equals(0xFF2B7330));
      expect(custom.wallColorHex, equals(0xFF20543E));
    });
  });

  group('BallparkConfig fence geometry and isHomeRun', () {
    const config = BallparkConfig(
      leftFieldDistance: 330.0,
      centerFieldDistance: 405.0,
      rightFieldDistance: 325.0,
      wallHeight: 10.0,
    );

    test('fenceDistanceAtAngle hits exact LF, CF, and RF endpoints and curves through gaps', () {
      expect(config.fenceDistanceAtAngle(-45.0), closeTo(330.0, 1e-6));
      expect(config.fenceDistanceAtAngle(0.0), closeTo(405.0, 1e-6));
      expect(config.fenceDistanceAtAngle(45.0), closeTo(325.0, 1e-6));

      final lcGap = config.fenceDistanceAtAngle(-22.5);
      final rcGap = config.fenceDistanceAtAngle(22.5);
      expect(lcGap, greaterThan(330.0));
      expect(lcGap, lessThan(405.0));
      expect(rcGap, greaterThan(325.0));
      expect(rcGap, lessThan(405.0));

      // Out-of-range angles clamp cleanly to foul poles.
      expect(config.fenceDistanceAtAngle(-70.0), closeTo(330.0, 1e-6));
      expect(config.fenceDistanceAtAngle(70.0), closeTo(325.0, 1e-6));
    });

    test('fencePointAtAngle maps angle and elevation to exact Vec3 in feet', () {
      final cfTop = config.fencePointAtAngle(0.0, z: config.wallHeight);
      expect(cfTop.x, closeTo(0.0, 1e-6));
      expect(cfTop.y, closeTo(405.0, 1e-6));
      expect(cfTop.z, closeTo(10.0, 1e-6));

      final lfBase = config.fencePointAtAngle(-45.0);
      final expectedLfCoord = 330.0 / math.sqrt2;
      expect(lfBase.x, closeTo(-expectedLfCoord, 1e-6));
      expect(lfBase.y, closeTo(expectedLfCoord, 1e-6));
      expect(lfBase.z, equals(0.0));
    });

    test('detects home runs over CF, LF foul pole, RF foul pole, and power alleys', () {
      // Straightaway center field over 405 ft, 10 ft wall.
      expect(config.isHomeRun(0.0, 410.0, 15.0), isTrue);
      expect(config.isHomeRun(0.0, 405.0, 10.0), isTrue);

      // Left-field fair pole shot (335 ft at -45°).
      final lfCoord = 335.0 / math.sqrt2;
      expect(config.isHomeRun(-lfCoord, lfCoord, 18.0), isTrue);

      // Right-field fair pole shot (330 ft at +45°).
      final rfCoord = 330.0 / math.sqrt2;
      expect(config.isHomeRun(rfCoord, rfCoord, 12.0), isTrue);

      // Left-center gap shot beyond interpolated fence distance.
      final lcDist = config.fenceDistanceAtAngle(-22.5) + 5.0;
      final lcRad = -22.5 * math.pi / 180.0;
      final lcVec = Vec3(lcDist * math.sin(lcRad), lcDist * math.cos(lcRad), 20.0);
      expect(config.isHomeRunVec(lcVec), isTrue);
    });

    test('rejects balls short of fence, below wall height, foul, or behind home plate', () {
      // Short of CF fence even if very high.
      expect(config.isHomeRun(0.0, 390.0, 60.0), isFalse);

      // Beyond CF fence distance but below wall height (off the wall).
      expect(config.isHomeRun(0.0, 410.0, 9.5), isFalse);
      expect(config.isHomeRun(0.0, 405.0, 0.0), isFalse);

      // Foul territory (|x| > y) even at huge distance and height.
      expect(config.isHomeRun(-300.0, 200.0, 40.0), isFalse);
      expect(config.isHomeRun(300.0, 200.0, 40.0), isFalse);

      // Behind home plate (y <= 0).
      expect(config.isHomeRun(0.0, 0.0, 25.0), isFalse);
      expect(config.isHomeRun(0.0, -420.0, 25.0), isFalse);
    });

    test('respects asymmetric LF/RF fence dimensions and custom wall height', () {
      const shortPorchPark = BallparkConfig(
        leftFieldDistance: 360.0,
        centerFieldDistance: 410.0,
        rightFieldDistance: 305.0,
        wallHeight: 20.0,
      );

      // 320 ft down the RF line clears the 305 ft short porch at z = 22 ft.
      final coord320 = 320.0 / math.sqrt2;
      expect(shortPorchPark.isHomeRun(coord320, coord320, 22.0), isTrue);

      // Same 320 ft distance down the LF line falls 40 ft short of the 360 ft wall.
      expect(shortPorchPark.isHomeRun(-coord320, coord320, 22.0), isFalse);

      // 320 ft down RF line at z = 15 ft hits the 20 ft tall wall (not a HR).
      expect(shortPorchPark.isHomeRun(coord320, coord320, 15.0), isFalse);
    });
  });
}
