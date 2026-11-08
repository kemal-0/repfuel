import 'package:custom_tracker/features/training/data/training_types.dart';

const splitFormatExample =
    'Monday: Push\n'
    '- Bench press 4x8-10 rest 90\n'
    '- Overhead press 3x10\n'
    'Tuesday: Pull\n'
    '- Pull-ups 4x6-8\n'
    '- Plank 3x45s\n'
    'Wednesday: Rest\n'
    'Thursday: Legs\n'
    '- Squat 4x6-8 rest 2:00\n'
    '- Farmer walk 3x40m';

class ParsedExercise {
  const ParsedExercise({
    required this.name,
    required this.sets,
    required this.target,
    required this.kind,
    this.rest,
  });

  final String name;
  final int sets;
  final TargetRange target;
  final TargetRange? rest;
  final ExerciseKind kind;
}

class ParsedDay {
  const ParsedDay({
    required this.weekday,
    required this.name,
    required this.exercises,
  });

  final int weekday;
  final String name;
  final List<ParsedExercise> exercises;

  bool get isRest => name.isEmpty;
}

const _defaultSets = 3;
const _defaultTarget = TargetRange(8, 12);

const _weekdays = <String, int>{
  'monday': 1,
  'mon': 1,
  'tuesday': 2,
  'tue': 2,
  'tues': 2,
  'wednesday': 3,
  'wed': 3,
  'thursday': 4,
  'thu': 4,
  'thur': 4,
  'thurs': 4,
  'friday': 5,
  'fri': 5,
  'saturday': 6,
  'sat': 6,
  'sunday': 7,
  'sun': 7,
  'pazartesi': 1,
  'pzt': 1,
  'sali': 2,
  'sal': 2,
  'carsamba': 3,
  'car': 3,
  'persembe': 4,
  'per': 4,
  'cuma': 5,
  'cum': 5,
  'cumartesi': 6,
  'cmt': 6,
  'pazar': 7,
  'paz': 7,
};

const _restNames = {
  'rest',
  'off',
  'dinlenme',
  'izin',
  'rest day',
  'off day',
  'day off',
  'dinlenme gunu',
  'izin gunu',
};

const _time = r'\d+(?::\d{2})?';
const _timeUnit =
    r'(?:minutes|minute|min|dakika|dk|seconds|second|secs|sec|saniye|sn|s)';
const _restWord = r'(?:rest|dinlenme|dinlen|ara)';
const _range = r'(\d+)(?:\s*[-–—]\s*(\d+))?';
const _targetUnit =
    r'(?:\s*(kilometres|kilometre|kilometers|kilometer|km|metres|metre|'
    r'meters|meter|mt|minutes|minute|min|dakika|dk|seconds|second|secs|sec|'
    r'saniye|sn|s|m)\b)?';

final _header = RegExp(r'^\s*#*\s*([^\s:\-–—]+)(?:\s*[:\-–—]\s*(.*?))?\s*$');
final _bullet = RegExp(r'^\s*(?:[-*•–—]+|\d+[.)])\s*');
final _restAfter = RegExp(
  '\\b$_restWord\\s*[:=]?\\s*($_time)(?:\\s*[-–—]\\s*($_time))?'
  '(?:\\s*($_timeUnit)\\b)?',
  caseSensitive: false,
);
final _restBefore = RegExp(
  '(?<![\\w:])($_time)(?:\\s*[-–—]\\s*($_time))?\\s*($_timeUnit)?\\s*'
  '$_restWord\\b',
  caseSensitive: false,
);
final _schemeX = RegExp(
  '(?<![\\w.])(\\d+)\\s*[x×*]\\s*$_range$_targetUnit',
  caseSensitive: false,
);
final _schemeSets = RegExp(
  '(?<![\\w.])(\\d+)\\s*(?:sets?|seri)\\s*(?:of|x)?\\s*$_range$_targetUnit',
  caseSensitive: false,
);

String _fold(String text) {
  const map = {'ç': 'c', 'ş': 's', 'ğ': 'g', 'ö': 'o', 'ü': 'u'};
  var out = text
      .replaceAll('İ', 'i')
      .replaceAll('I', 'i')
      .replaceAll('ı', 'i')
      .toLowerCase();
  map.forEach((from, to) => out = out.replaceAll(from, to));
  return out.trim();
}

List<ParsedDay> parseSplitText(String text) {
  final days = <int, ParsedDay>{};
  int? weekday;
  var dayName = '';
  var exercises = <ParsedExercise>[];

  void flush() {
    final current = weekday;
    if (current != null) {
      days[current] = ParsedDay(
        weekday: current,
        name: dayName,
        exercises: exercises,
      );
    }
    exercises = [];
  }

  for (final raw in text.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty) continue;

    final header = _header.firstMatch(line);
    final day = header == null ? null : _weekdays[_fold(header.group(1)!)];
    if (day != null) {
      flush();
      weekday = day;
      final name = (header!.group(2) ?? '')
          .replaceAll(RegExp(r'[\s:]+$'), '')
          .trim();
      dayName = _restNames.contains(_fold(name)) ? '' : name;
      continue;
    }

    if (weekday == null) continue;
    final exercise = _parseExercise(line);
    if (exercise != null) exercises.add(exercise);
  }
  flush();

  return (days.values.toList()..sort((a, b) => a.weekday.compareTo(b.weekday)));
}

ParsedExercise? _parseExercise(String line) {
  var text = line.replaceFirst(_bullet, '');

  TargetRange? rest;
  final restHit = _findRest(text);
  if (restHit != null) {
    rest = restHit.$2;
    text = text.replaceRange(restHit.$1.start, restHit.$1.end, ' ');
  }

  var sets = _defaultSets;
  var target = _defaultTarget;
  var kind = ExerciseKind.weighted;
  final scheme = _schemeX.firstMatch(text) ?? _schemeSets.firstMatch(text);
  if (scheme != null) {
    sets = (int.tryParse(scheme.group(1)!) ?? _defaultSets).clamp(1, 20);
    final unit = scheme.group(4)?.toLowerCase();
    final factor = _unitFactor(unit);
    final low = (int.tryParse(scheme.group(2)!) ?? 0) * factor;
    final high = scheme.group(3) == null
        ? low
        : (int.tryParse(scheme.group(3)!) ?? 0) * factor;
    if (low > 0 && high > 0) {
      target = high < low ? TargetRange(high, low) : TargetRange(low, high);
    }
    kind = _unitKind(unit);
    text = text.replaceRange(scheme.start, scheme.end, ' ');
  }

  final name = text
      .replaceAll(RegExp(r'\(\s*[,;\s]*\)|\[\s*[,;\s]*\]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s:,;\-–—]+|[\s:,;\-–—]+$'), '')
      .trim();
  if (name.isEmpty) return null;

  return ParsedExercise(
    name: name,
    sets: sets,
    target: target,
    rest: rest,
    kind: kind,
  );
}

(Match, TargetRange)? _findRest(String text) {
  for (final match in _restAfter.allMatches(text)) {
    final range = _restRange(match);
    if (range != null) return (match, range);
  }
  for (final match in _restBefore.allMatches(text)) {
    if (match.group(3) == null && !match.group(0)!.contains(':')) continue;
    final range = _restRange(match);
    if (range != null) return (match, range);
  }
  return null;
}

TargetRange? _restRange(Match match) {
  final unit = match.group(3)?.toLowerCase();
  final low = _seconds(match.group(1)!, unit);
  final high = match.group(2) == null ? low : _seconds(match.group(2)!, unit);
  if (low == null || high == null || low <= 0) return null;
  return high < low ? TargetRange(high, low) : TargetRange(low, high);
}

int? _seconds(String token, String? unit) {
  final clock = token.split(':');
  if (clock.length == 2) {
    final minutes = int.tryParse(clock[0]);
    final seconds = int.tryParse(clock[1]);
    if (minutes == null || seconds == null || seconds >= 60) return null;
    return minutes * 60 + seconds;
  }
  final value = int.tryParse(token);
  if (value == null) return null;
  return _isMinutes(unit) ? value * 60 : value;
}

bool _isMinutes(String? unit) => switch (unit) {
  'min' || 'minute' || 'minutes' || 'dk' || 'dakika' => true,
  _ => false,
};

bool _isKm(String? unit) => switch (unit) {
  'km' || 'kilometre' || 'kilometres' || 'kilometer' || 'kilometers' => true,
  _ => false,
};

int _unitFactor(String? unit) {
  if (_isMinutes(unit)) return 60;
  if (_isKm(unit)) return 1000;
  return 1;
}

ExerciseKind _unitKind(String? unit) {
  if (unit == null) return ExerciseKind.weighted;
  if (_isMinutes(unit)) return ExerciseKind.isometric;
  return switch (unit) {
    's' ||
    'sec' ||
    'secs' ||
    'second' ||
    'seconds' ||
    'saniye' ||
    'sn' => ExerciseKind.isometric,
    _ => ExerciseKind.distance,
  };
}
