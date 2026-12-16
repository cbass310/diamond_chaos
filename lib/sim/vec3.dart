import 'dart:math' as math;

/// Immutable 3D vector in world coordinates (feet, ft/s, or ft/s²).
///
/// Coordinate convention:
/// - `x`: left/right from home plate (`-x` = left field / 3B, `+x` = right field / 1B)
/// - `y`: distance toward center field (home plate at `0.0`, mound at `60.5`)
/// - `z`: height above ground (`0.0` = ground level)
class Vec3 {
  const Vec3(this.x, this.y, this.z);

  static const Vec3 zero = Vec3(0.0, 0.0, 0.0);

  final double x;
  final double y;
  final double z;

  Vec3 operator +(Vec3 other) => Vec3(x + other.x, y + other.y, z + other.z);

  Vec3 operator -(Vec3 other) => Vec3(x - other.x, y - other.y, z - other.z);

  Vec3 operator -() => Vec3(-x, -y, -z);

  Vec3 operator *(double scalar) => Vec3(x * scalar, y * scalar, z * scalar);

  Vec3 operator /(double scalar) => Vec3(x / scalar, y / scalar, z / scalar);

  double get lengthSquared => x * x + y * y + z * z;

  double get length => math.sqrt(lengthSquared);

  double get horizontalLength => math.sqrt(x * x + y * y);

  double dot(Vec3 other) => x * other.x + y * other.y + z * other.z;

  double distanceTo(Vec3 other) => (this - other).length;

  Vec3 normalized() {
    final len = length;
    if (len == 0.0) {
      return Vec3.zero;
    }
    return this / len;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Vec3 &&
          runtimeType == other.runtimeType &&
          x == other.x &&
          y == other.y &&
          z == other.z;

  @override
  int get hashCode => Object.hash(x, y, z);

  @override
  String toString() =>
      'Vec3(${x.toStringAsFixed(3)}, ${y.toStringAsFixed(3)}, ${z.toStringAsFixed(3)})';
}
