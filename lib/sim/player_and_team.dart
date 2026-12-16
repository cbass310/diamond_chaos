import 'at_bat_controller.dart';

/// Streamlined pure-Dart baseball player with `0–100` hitting, athletic,
/// defensive, and pitching ratings.
class Player {
  const Player({
    required this.id,
    required this.name,
    required this.jerseyNumber,
    required this.position,
    this.bats = BatterHandedness.right,
    required this.contact,
    required this.power,
    required this.vision,
    required this.speed,
    required this.arm,
    required this.fielding,
    this.velocity = 50,
    this.breakRating = 50,
    this.stamina = 50,
  }) : assert(contact >= 0 && contact <= 100),
       assert(power >= 0 && power <= 100),
       assert(vision >= 0 && vision <= 100),
       assert(speed >= 0 && speed <= 100),
       assert(arm >= 0 && arm <= 100),
       assert(fielding >= 0 && fielding <= 100),
       assert(velocity >= 0 && velocity <= 100),
       assert(breakRating >= 0 && breakRating <= 100),
       assert(stamina >= 0 && stamina <= 100);

  final String id;
  final String name;
  final int jerseyNumber;

  /// Defensive position label (`C`, `1B`, `2B`, `3B`, `SS`, `LF`, `CF`, `RF`, `DH`, `P`).
  final String position;
  final BatterHandedness bats;

  // Position-player ratings (0–100).
  final int contact;
  final int power;
  final int vision;
  final int speed;
  final int arm;
  final int fielding;

  // Pitcher ratings (0–100).
  final int velocity;
  final int breakRating;
  final int stamina;

  /// Maps `speed` (`0–100`) to world sprint speed in feet per second (`21.0..30.0 ft/s`).
  double get sprintSpeedFps => 21.0 + (speed / 100.0) * 9.0;

  /// Maps pitcher `velocity` (`0–100`) to a release-speed offset in MPH (`-5.0..+5.0`).
  double get pitchVelocityOffsetMph => ((velocity - 50) / 50.0) * 5.0;

  /// Maps pitcher `breakRating` (`0–100`) to a Magnus break multiplier (`0.75..1.25`).
  double get pitchBreakMultiplier => 0.75 + (breakRating / 100.0) * 0.50;
}

/// Pure-Dart baseball team with a 9-batter lineup, starting pitcher, identity,
/// and retro ARGB hex colors.
class Team {
  const Team({
    required this.id,
    required this.city,
    required this.name,
    required this.abbreviation,
    required this.identity,
    required this.primaryColorHex,
    required this.secondaryColorHex,
    required this.accentColorHex,
    required this.lineup,
    required this.startingPitcher,
  });

  final String id;
  final String city;
  final String name;
  final String abbreviation;
  final String identity;

  /// Team colors stored as pure-Dart ARGB hex integers (e.g. `0xFF1A2E66`).
  final int primaryColorHex;
  final int secondaryColorHex;
  final int accentColorHex;

  /// 9-batter starting batting order.
  final List<Player> lineup;

  /// Team's starting pitcher.
  final Player startingPitcher;

  String get fullName => '$city $name';

  /// Returns the batter at batting-order slot [slotIndex] (wraps modulo 9).
  Player batterAtSlot(int slotIndex) => lineup[slotIndex % lineup.length];

  double get averagePower =>
      lineup.fold<int>(0, (sum, p) => sum + p.power) / lineup.length;

  double get averageSpeed =>
      lineup.fold<int>(0, (sum, p) => sum + p.speed) / lineup.length;

  double get averageFielding =>
      lineup.fold<int>(0, (sum, p) => sum + p.fielding) / lineup.length;

  double get averageContact =>
      lineup.fold<int>(0, (sum, p) => sum + p.contact) / lineup.length;
}

/// Four fictional retro baseball clubs with distinct statistical identities.
abstract final class PresetTeams {
  /// **Power Sluggers**: Towering home-run lineup with massive power ratings.
  static const Team metroBombers = Team(
    id: 'metro_bombers',
    city: 'Metro',
    name: 'Bombers',
    abbreviation: 'MTR',
    identity: 'Power Sluggers',
    primaryColorHex: 0xFF1A2E66,
    secondaryColorHex: 0xFFFFD84D,
    accentColorHex: 0xFFD63232,
    startingPitcher: Player(
      id: 'mtr_sp',
      name: 'Brick Kovacs',
      jerseyNumber: 44,
      position: 'P',
      contact: 35,
      power: 45,
      vision: 40,
      speed: 38,
      arm: 88,
      fielding: 65,
      velocity: 88,
      breakRating: 74,
      stamina: 80,
    ),
    lineup: [
      Player(
        id: 'mtr_1',
        name: 'Jace Monroe',
        jerseyNumber: 7,
        position: 'CF',
        bats: BatterHandedness.left,
        contact: 76,
        power: 80,
        vision: 74,
        speed: 72,
        arm: 75,
        fielding: 74,
      ),
      Player(
        id: 'mtr_2',
        name: 'Dante Vega',
        jerseyNumber: 24,
        position: 'RF',
        bats: BatterHandedness.right,
        contact: 78,
        power: 91,
        vision: 72,
        speed: 58,
        arm: 85,
        fielding: 70,
      ),
      Player(
        id: 'mtr_3',
        name: 'Rex Hammer',
        jerseyNumber: 99,
        position: '1B',
        bats: BatterHandedness.right,
        contact: 74,
        power: 98,
        vision: 76,
        speed: 42,
        arm: 72,
        fielding: 68,
      ),
      Player(
        id: 'mtr_4',
        name: 'Titus Boone',
        jerseyNumber: 34,
        position: 'DH',
        bats: BatterHandedness.left,
        contact: 72,
        power: 96,
        vision: 70,
        speed: 40,
        arm: 68,
        fielding: 60,
      ),
      Player(
        id: 'mtr_5',
        name: 'Vance Ortiz',
        jerseyNumber: 15,
        position: '3B',
        bats: BatterHandedness.right,
        contact: 75,
        power: 90,
        vision: 73,
        speed: 52,
        arm: 86,
        fielding: 72,
      ),
      Player(
        id: 'mtr_6',
        name: 'Mack Delgado',
        jerseyNumber: 28,
        position: 'LF',
        bats: BatterHandedness.left,
        contact: 70,
        power: 88,
        vision: 68,
        speed: 55,
        arm: 74,
        fielding: 66,
      ),
      Player(
        id: 'mtr_7',
        name: 'Buster Hale',
        jerseyNumber: 12,
        position: 'C',
        bats: BatterHandedness.right,
        contact: 69,
        power: 84,
        vision: 75,
        speed: 38,
        arm: 82,
        fielding: 74,
      ),
      Player(
        id: 'mtr_8',
        name: 'Leo Cruz',
        jerseyNumber: 6,
        position: 'SS',
        bats: BatterHandedness.right,
        contact: 73,
        power: 78,
        vision: 70,
        speed: 68,
        arm: 80,
        fielding: 75,
      ),
      Player(
        id: 'mtr_9',
        name: 'Toby Vance',
        jerseyNumber: 4,
        position: '2B',
        bats: BatterHandedness.left,
        contact: 75,
        power: 76,
        vision: 74,
        speed: 66,
        arm: 72,
        fielding: 73,
      ),
    ],
  );

  /// **Speed & Defense**: Track-team baserunners and vacuum-cleaner glovemen.
  static const Team bayCityBlaze = Team(
    id: 'bay_city_blaze',
    city: 'Bay City',
    name: 'Blaze',
    abbreviation: 'BLZ',
    identity: 'Speed & Defense',
    primaryColorHex: 0xFF0E6B6B,
    secondaryColorHex: 0xFFFF7A1A,
    accentColorHex: 0xFFF4F1E6,
    startingPitcher: Player(
      id: 'blz_sp',
      name: 'Kip Sato',
      jerseyNumber: 21,
      position: 'P',
      contact: 50,
      power: 35,
      vision: 58,
      speed: 68,
      arm: 82,
      fielding: 84,
      velocity: 84,
      breakRating: 82,
      stamina: 82,
    ),
    lineup: [
      Player(
        id: 'blz_1',
        name: 'Dash Kim',
        jerseyNumber: 1,
        position: 'CF',
        bats: BatterHandedness.left,
        contact: 86,
        power: 52,
        vision: 85,
        speed: 98,
        arm: 84,
        fielding: 95,
      ),
      Player(
        id: 'blz_2',
        name: 'Rico Mendez',
        jerseyNumber: 2,
        position: 'SS',
        bats: BatterHandedness.right,
        contact: 84,
        power: 58,
        vision: 82,
        speed: 93,
        arm: 90,
        fielding: 96,
      ),
      Player(
        id: 'blz_3',
        name: 'Trey Wilder',
        jerseyNumber: 9,
        position: 'RF',
        bats: BatterHandedness.left,
        contact: 82,
        power: 68,
        vision: 80,
        speed: 90,
        arm: 92,
        fielding: 90,
      ),
      Player(
        id: 'blz_4',
        name: 'Devon Brooks',
        jerseyNumber: 23,
        position: 'LF',
        bats: BatterHandedness.right,
        contact: 80,
        power: 72,
        vision: 76,
        speed: 88,
        arm: 82,
        fielding: 88,
      ),
      Player(
        id: 'blz_5',
        name: 'Niko Alvarez',
        jerseyNumber: 14,
        position: '3B',
        bats: BatterHandedness.right,
        contact: 79,
        power: 66,
        vision: 78,
        speed: 84,
        arm: 88,
        fielding: 91,
      ),
      Player(
        id: 'blz_6',
        name: 'Sammy Cho',
        jerseyNumber: 5,
        position: '2B',
        bats: BatterHandedness.left,
        contact: 83,
        power: 54,
        vision: 84,
        speed: 92,
        arm: 80,
        fielding: 93,
      ),
      Player(
        id: 'blz_7',
        name: 'Owen Mercer',
        jerseyNumber: 18,
        position: '1B',
        bats: BatterHandedness.left,
        contact: 78,
        power: 65,
        vision: 79,
        speed: 76,
        arm: 78,
        fielding: 89,
      ),
      Player(
        id: 'blz_8',
        name: 'Eliot Park',
        jerseyNumber: 10,
        position: 'C',
        bats: BatterHandedness.right,
        contact: 76,
        power: 56,
        vision: 81,
        speed: 74,
        arm: 91,
        fielding: 92,
      ),
      Player(
        id: 'blz_9',
        name: 'Jett Reyes',
        jerseyNumber: 3,
        position: 'DH',
        bats: BatterHandedness.left,
        contact: 81,
        power: 55,
        vision: 80,
        speed: 94,
        arm: 76,
        fielding: 82,
      ),
    ],
  );

  /// **Pitching Aces**: Dominant frontline rotation backed by disciplined vision.
  static const Team summitAces = Team(
    id: 'summit_aces',
    city: 'Summit',
    name: 'Aces',
    abbreviation: 'SMT',
    identity: 'Pitching Aces',
    primaryColorHex: 0xFF1D4D33,
    secondaryColorHex: 0xFFF2E8C9,
    accentColorHex: 0xFFD6A32E,
    startingPitcher: Player(
      id: 'smt_sp',
      name: 'Cole Vance',
      jerseyNumber: 31,
      position: 'P',
      contact: 42,
      power: 38,
      vision: 55,
      speed: 52,
      arm: 95,
      fielding: 82,
      velocity: 97,
      breakRating: 95,
      stamina: 94,
    ),
    lineup: [
      Player(
        id: 'smt_1',
        name: 'Miles Grant',
        jerseyNumber: 8,
        position: 'CF',
        bats: BatterHandedness.left,
        contact: 79,
        power: 66,
        vision: 84,
        speed: 80,
        arm: 80,
        fielding: 84,
      ),
      Player(
        id: 'smt_2',
        name: 'Caleb Frost',
        jerseyNumber: 19,
        position: '2B',
        bats: BatterHandedness.right,
        contact: 81,
        power: 64,
        vision: 86,
        speed: 75,
        arm: 78,
        fielding: 83,
      ),
      Player(
        id: 'smt_3',
        name: 'Grant Wilder',
        jerseyNumber: 22,
        position: 'RF',
        bats: BatterHandedness.left,
        contact: 80,
        power: 78,
        vision: 82,
        speed: 70,
        arm: 86,
        fielding: 80,
      ),
      Player(
        id: 'smt_4',
        name: 'Nolan Briggs',
        jerseyNumber: 33,
        position: '1B',
        bats: BatterHandedness.right,
        contact: 77,
        power: 82,
        vision: 79,
        speed: 54,
        arm: 76,
        fielding: 80,
      ),
      Player(
        id: 'smt_5',
        name: 'Hector Silva',
        jerseyNumber: 16,
        position: '3B',
        bats: BatterHandedness.right,
        contact: 76,
        power: 76,
        vision: 78,
        speed: 64,
        arm: 85,
        fielding: 82,
      ),
      Player(
        id: 'smt_6',
        name: 'Wyatt Boone',
        jerseyNumber: 27,
        position: 'LF',
        bats: BatterHandedness.left,
        contact: 75,
        power: 74,
        vision: 77,
        speed: 69,
        arm: 78,
        fielding: 79,
      ),
      Player(
        id: 'smt_7',
        name: 'Gavin Marsh',
        jerseyNumber: 11,
        position: 'C',
        bats: BatterHandedness.right,
        contact: 74,
        power: 68,
        vision: 85,
        speed: 50,
        arm: 88,
        fielding: 88,
      ),
      Player(
        id: 'smt_8',
        name: 'Jude Parker',
        jerseyNumber: 13,
        position: 'SS',
        bats: BatterHandedness.right,
        contact: 76,
        power: 62,
        vision: 80,
        speed: 78,
        arm: 84,
        fielding: 85,
      ),
      Player(
        id: 'smt_9',
        name: 'Beau Miller',
        jerseyNumber: 29,
        position: 'DH',
        bats: BatterHandedness.left,
        contact: 78,
        power: 72,
        vision: 81,
        speed: 66,
        arm: 72,
        fielding: 74,
      ),
    ],
  );

  /// **Contact & Grit**: Relentless high-contact, eagle-eyed balanced lineup.
  static const Team ironworksGrinders = Team(
    id: 'ironworks_grinders',
    city: 'Ironworks',
    name: 'Grinders',
    abbreviation: 'IRN',
    identity: 'Contact & Grit',
    primaryColorHex: 0xFF9E1F28,
    secondaryColorHex: 0xFF28313E,
    accentColorHex: 0xFFE8C864,
    startingPitcher: Player(
      id: 'irn_sp',
      name: 'Hank Kowalski',
      jerseyNumber: 55,
      position: 'P',
      contact: 48,
      power: 42,
      vision: 62,
      speed: 48,
      arm: 85,
      fielding: 78,
      velocity: 86,
      breakRating: 86,
      stamina: 90,
    ),
    lineup: [
      Player(
        id: 'irn_1',
        name: 'Louie Santos',
        jerseyNumber: 17,
        position: '2B',
        bats: BatterHandedness.left,
        contact: 92,
        power: 64,
        vision: 94,
        speed: 82,
        arm: 78,
        fielding: 84,
      ),
      Player(
        id: 'irn_2',
        name: 'Artie Bell',
        jerseyNumber: 20,
        position: 'CF',
        bats: BatterHandedness.right,
        contact: 90,
        power: 70,
        vision: 90,
        speed: 80,
        arm: 82,
        fielding: 85,
      ),
      Player(
        id: 'irn_3',
        name: 'Sal Moreno',
        jerseyNumber: 25,
        position: '1B',
        bats: BatterHandedness.left,
        contact: 91,
        power: 82,
        vision: 92,
        speed: 62,
        arm: 76,
        fielding: 82,
      ),
      Player(
        id: 'irn_4',
        name: 'Bo Gallagher',
        jerseyNumber: 42,
        position: 'LF',
        bats: BatterHandedness.right,
        contact: 88,
        power: 84,
        vision: 86,
        speed: 68,
        arm: 80,
        fielding: 78,
      ),
      Player(
        id: 'irn_5',
        name: 'Rudy Franco',
        jerseyNumber: 30,
        position: 'RF',
        bats: BatterHandedness.left,
        contact: 87,
        power: 78,
        vision: 88,
        speed: 72,
        arm: 86,
        fielding: 80,
      ),
      Player(
        id: 'irn_6',
        name: 'Mitch Novak',
        jerseyNumber: 26,
        position: '3B',
        bats: BatterHandedness.right,
        contact: 86,
        power: 76,
        vision: 85,
        speed: 66,
        arm: 84,
        fielding: 82,
      ),
      Player(
        id: 'irn_7',
        name: 'Vinnie Rossi',
        jerseyNumber: 12,
        position: 'C',
        bats: BatterHandedness.right,
        contact: 85,
        power: 72,
        vision: 89,
        speed: 55,
        arm: 84,
        fielding: 85,
      ),
      Player(
        id: 'irn_8',
        name: 'Otis Delgado',
        jerseyNumber: 10,
        position: 'SS',
        bats: BatterHandedness.right,
        contact: 86,
        power: 68,
        vision: 87,
        speed: 78,
        arm: 84,
        fielding: 86,
      ),
      Player(
        id: 'irn_9',
        name: 'Gus Turner',
        jerseyNumber: 35,
        position: 'DH',
        bats: BatterHandedness.left,
        contact: 84,
        power: 75,
        vision: 86,
        speed: 64,
        arm: 74,
        fielding: 74,
      ),
    ],
  );

  /// All 4 fictional retro preset teams.
  static const List<Team> all = [
    metroBombers,
    bayCityBlaze,
    summitAces,
    ironworksGrinders,
  ];
}
