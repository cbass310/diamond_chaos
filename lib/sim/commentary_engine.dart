import 'dart:math' as math;

/// Play-by-play commentary categories supported by [CommentaryEngine].
enum CommentaryEvent {
  strikeout,
  barrelHit,
  overthrow,
  pitchingFatigue,
  moonshotHomeRun,
  inningTransition,
  foulBall,
  outInPlay,
  walk,
}

/// Pure-Dart broadcast play-by-play engine generating witty, cheeky,
/// non-repetitive lines using per-category shuffle bags so lines exhaust their
/// entire pool before recycling and never repeat back-to-back.
class CommentaryEngine {
  CommentaryEngine({int? seed, math.Random? random})
    : _rng = random ?? math.Random(seed ?? 1995);

  final math.Random _rng;
  final Map<CommentaryEvent, List<int>> _decks = <CommentaryEvent, List<int>>{};
  final Map<CommentaryEvent, int> _lastIndex = <CommentaryEvent, int>{};

  static const Map<CommentaryEvent, List<String>> _templates = {
    CommentaryEvent.strikeout: [
      'Ring ’em up! {pitcher} just sold {batter} a one-way ticket to the bench.',
      '{batter} swung so hard at that {pitch} the upper deck felt a breeze!',
      'Punch out! {pitcher} painted that {pitch} like a museum piece.',
      'Sit down, {batter}! That {pitch} had more bite than a ballpark mustard dog.',
      'Strike three! {batter} is walking back wondering where that {pitch} went.',
      'Got ’em! {pitcher} made {batter} look like they were swinging a garden hose.',
      'Frozen solid! {batter} stared at that {pitch} like it owed them rent.',
      'Another K in the book—{pitcher} is dealing pure filth out there!',
      'Wave goodbye to that {pitch}, {batter}! Strike three!',
      'Back to the dugout! {pitcher} just folded {batter} like a lawn chair.',
    ],
    CommentaryEvent.barrelHit: [
      '{exitVelo} MPH off the bat—somebody check that baseball for dents!',
      'A laser beam from {batter} at {exitVelo} MPH that nearly tore the cover off!',
      'Pure barrel! {batter} smoked a {exitVelo} MPH {hitLabel} into the gap.',
      'Whoa! {batter} just turned that pitch into a {exitVelo} MPH screaming souvenir.',
      'Rocket fuel! {batter} tags it at {exitVelo} MPH for a scorching {hitLabel}.',
      'Right on the screws! {batter} rips a {exitVelo} MPH {hitLabel}—fielders didn’t even blink.',
      'That bat crack echoed to the parking lot—{exitVelo} MPH {hitLabel} by {batter}!',
      'Sweet-spot perfection! {batter} hammers a {exitVelo} MPH line shot.',
      'Nothing cheap about that one—{batter} blisters a {exitVelo} MPH {hitLabel}!',
      'Loud contact! {batter} tattooed it at {exitVelo} MPH!',
    ],
    CommentaryEvent.overthrow: [
      'Heads up in the dugout! That throw to {base} just booked a window seat.',
      'Yikes—{fielder} fired a red-zone rocket three zip codes past {base}!',
      'Wild heave past {base}! Even a 10-foot first baseman isn’t snagging that one.',
      'Air-mail special from {fielder}! That throw sailed way over {base}.',
      'Uh oh—{fielder} overcooked the meter and launched it past {base}!',
      'The ball boy just made the cleanest catch of the inning past {base}.',
      'Too much mustard on it! {fielder} sails the throw wildly beyond {base}.',
      'Souvenir for the front row! That overthrow past {base} lets the runner cruise safely.',
    ],
    CommentaryEvent.pitchingFatigue: [
      '{pitcher} is at {pitches} pitches and breathing like they just ran the warning track!',
      'Gas tank reads {stamina}%—{pitcher}’s fastball is starting to look like batting practice.',
      'Somebody ring the bullpen phone; {pitcher} is running on fumes at {stamina}% stamina!',
      '{pitcher} wipes the brow at {pitches} pitches—the pitch meter is getting mighty tight.',
      'Heavy arm alert! {pitcher} is down to {stamina}% and losing zip off the heater.',
      '{pitcher} has thrown {pitches} pitches—even the catcher looks tired watching this.',
      'Fatigue creeping in at {stamina}%! {pitcher} is digging deep to find the strike zone.',
      'At {pitches} pitches, {pitcher} is running purely on grit and sunflower seeds.',
    ],
    CommentaryEvent.moonshotHomeRun: [
      'GOODBYE BASEBALL! {batter} launches a {distance}-foot moonshot into orbit!',
      '{distance} FEET! Air traffic control just cleared {batter}’s {exitVelo} MPH nuke for takeoff!',
      'That ball had a family, {batter}—{distance} feet at {launchAngle} degrees!',
      'CRUSHED! {batter} sends a {exitVelo} MPH souvenir {distance} feet into the night!',
      'No doubter! {batter} admiring a {distance}-foot towering blast ({launchAngle}°)!!',
      'Put it on the scoreboard! {batter} obliterated that pitch {distance} feet!',
      'Someone call NASA—{batter} just put a {exitVelo} MPH baseball {distance} feet away!',
      'Way back, WAY GONE! {batter} demolishes a {distance}-foot home run!',
      'Standing ovation! {batter} unloads a {distance}-foot absolute tape-measure bomb!',
      'Boom goes the ballpark! {distance} feet at {exitVelo} MPH off {batter}’s barrel!',
    ],
    CommentaryEvent.inningTransition: [
      'Organ’s firing up! Stretch your legs—{half} of inning {inning} coming up for {team}.',
      'Side retired! Grab some peanuts while {team} steps in for the {half} of the {inning}.',
      'Three down! Cue the ballpark organ—{team} brings the bats out in the {half} of inning {inning}.',
      'Switching sides! {team} looks to spark a rally in the {half} of inning {inning}.',
      'Inning flip! Fresh chalk on the mind as {team} opens the {half} of inning {inning}.',
      'That retires the side—time for {team} to go to work in the {half} of inning {inning}!',
      'Charge!! The organ is rolling and {team} is up in the {half} of inning {inning}.',
      'Gloves down, bats up! {team} heads to the dish for the {half} of inning {inning}.',
    ],
    CommentaryEvent.foulBall: [
      'Foul ball! Keep your nachos safe down the line, folks.',
      '{batter} fights it off into the seats—still alive in the count!',
      'Screaming foul! A fan in section 104 just made a barehand grab.',
      '{batter} stays alive with a loud foul—battle continues!',
      'Just missed squaring that one up—foul territory saves the pitcher.',
      'Souvenir alert! {batter} fouls it sharply out of play.',
    ],
    CommentaryEvent.outInPlay: [
      'Snagged cleanly by {fielder}! That’s a crisp out at {base}.',
      'Textbook leather! {fielder} shuts the door at {base}.',
      'Flash the glove! {fielder} makes it look routine for the out.',
      'Nice scoop and laser to {base}—not today, baserunner!',
      'Retired at {base}! The defense is earning its sunflower seeds tonight.',
      'Clean play by {fielder}—one pitch, one out!',
    ],
    CommentaryEvent.walk: [
      'Ball four! {batter} tosses the shin guard and strolls to first.',
      'Free pass! {batter} shows eagle eyes and earns the walk.',
      'Too far off the plate—{batter} takes first without lifting the bat.',
      'Patience pays off! {batter} draws the four-ball walk.',
      'Ball four! Pitcher missed the spot and hands {batter} first base.',
      'Disciplined take by {batter}—runner aboard on the walk!',
    ],
  };

  /// Number of distinct templates in the pool for [event].
  int poolSizeFor(CommentaryEvent event) => _templates[event]!.length;

  /// Generates a witty strikeout call.
  String callStrikeout({
    required String batterName,
    required String pitcherName,
    String pitchName = 'heater',
  }) {
    return _nextFilled(CommentaryEvent.strikeout, {
      'batter': batterName,
      'pitcher': pitcherName,
      'pitch': pitchName,
    });
  }

  /// Generates a barrel-hit call featuring exit velocity.
  String callBarrelHit({
    required String batterName,
    required double exitVelocityMph,
    String hitLabel = 'base hit',
  }) {
    return _nextFilled(CommentaryEvent.barrelHit, {
      'batter': batterName,
      'exitVelo': exitVelocityMph.toStringAsFixed(1),
      'hitLabel': hitLabel,
    });
  }

  /// Generates a cheeky overthrow call.
  String callOverthrow({
    String targetBaseLabel = '1B',
    String fielderLabel = 'DEF',
  }) {
    return _nextFilled(CommentaryEvent.overthrow, {
      'base': targetBaseLabel,
      'fielder': fielderLabel,
    });
  }

  /// Generates a pitching fatigue call with pitch count & stamina remaining.
  String callPitchingFatigue({
    required String pitcherName,
    required int pitchCount,
    required double staminaRemaining,
  }) {
    return _nextFilled(CommentaryEvent.pitchingFatigue, {
      'pitcher': pitcherName,
      'pitches': '$pitchCount',
      'stamina': '${staminaRemaining.round()}',
    });
  }

  /// Generates a moonshot Home Run call with distance, exit velocity, and launch angle.
  String callMoonshotHomeRun({
    required String batterName,
    required double distanceFt,
    required double exitVelocityMph,
    required double launchAngleDeg,
  }) {
    return _nextFilled(CommentaryEvent.moonshotHomeRun, {
      'batter': batterName,
      'distance': '${distanceFt.round()}',
      'exitVelo': exitVelocityMph.toStringAsFixed(1),
      'launchAngle': launchAngleDeg.toStringAsFixed(1),
    });
  }

  /// Generates a half-inning transition call.
  String callInningTransition({
    required int inning,
    required bool isTop,
    required String battingTeamName,
  }) {
    return _nextFilled(CommentaryEvent.inningTransition, {
      'half': isTop ? 'top' : 'bottom',
      'inning': '$inning',
      'team': battingTeamName,
    });
  }

  /// Generates a defensive out call.
  String callOutInPlay({
    required String fielderLabel,
    String targetBaseLabel = '1B',
  }) {
    return _nextFilled(CommentaryEvent.outInPlay, {
      'fielder': fielderLabel,
      'base': targetBaseLabel,
    });
  }

  /// Generates a foul-ball call.
  String callFoulBall({required String batterName}) {
    return _nextFilled(CommentaryEvent.foulBall, {'batter': batterName});
  }

  /// Generates a walk call.
  String callWalk({required String batterName}) {
    return _nextFilled(CommentaryEvent.walk, {'batter': batterName});
  }

  String _nextFilled(CommentaryEvent event, Map<String, String> values) {
    final pool = _templates[event]!;
    final deck = _decks.putIfAbsent(event, () => <int>[]);

    if (deck.isEmpty) {
      deck.addAll(List<int>.generate(pool.length, (i) => i));
      _shuffle(deck);
      // Guarantee no back-to-back repeat across reshuffle boundaries.
      final prev = _lastIndex[event];
      if (prev != null && deck.length > 1 && deck.last == prev) {
        final swapIdx = _rng.nextInt(deck.length - 1);
        final tmp = deck.last;
        deck[deck.length - 1] = deck[swapIdx];
        deck[swapIdx] = tmp;
      }
    }

    final idx = deck.removeLast();
    _lastIndex[event] = idx;

    var line = pool[idx];
    values.forEach((key, value) {
      line = line.replaceAll('{$key}', value);
    });
    return line;
  }

  void _shuffle(List<int> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = _rng.nextInt(i + 1);
      final tmp = list[i];
      list[i] = list[j];
      list[j] = tmp;
    }
  }
}
