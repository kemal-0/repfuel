import 'package:custom_tracker/shared/units.dart';

enum ExerciseKind {
  weighted('Weighted', 'Reps', ''),
  bodyweight('Bodyweight', 'Reps', ''),
  isometric('Isometric', 'Seconds', ' s'),
  distance('Distance', 'Metres', ' m');

  const ExerciseKind(this.label, this.amountLabel, this.targetSuffix);

  final String label;
  final String amountLabel;
  final String targetSuffix;

  bool get usesWeight => this == ExerciseKind.weighted;

  String get amountUnit => switch (this) {
    ExerciseKind.isometric => 's',
    ExerciseKind.distance => 'm',
    _ => 'reps',
  };

  String get chartUnit => usesWeight ? Units.weight.label : amountUnit;

  double display(double value) => usesWeight ? Units.fromKg(value) : value;

  static ExerciseKind fromName(String? name) => ExerciseKind.values.firstWhere(
    (kind) => kind.name == name,
    orElse: () => ExerciseKind.weighted,
  );
}

class TargetRange {
  const TargetRange(this.min, this.max);

  final int min;
  final int max;

  String get label => min == max ? '$min' : '$min–$max';

  String get clockLabel =>
      min == max ? _clock(min) : '${_clock(min)}–${_clock(max)}';

  static String _clock(int seconds) => seconds < 60
      ? '${seconds}s'
      : '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  static TargetRange? parse(String text) {
    final parts = text
        .trim()
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .split('-')
        .map((part) => part.trim())
        .toList();
    if (parts.isEmpty || parts.length > 2) return null;
    final low = _value(parts.first);
    final high = _value(parts.last);
    if (low == null || high == null || low <= 0 || high < low) return null;
    return TargetRange(low, high);
  }

  static int? _value(String token) {
    final clock = token.split(':');
    if (clock.length == 2) {
      final minutes = int.tryParse(clock[0]);
      final seconds = int.tryParse(clock[1]);
      if (minutes == null || seconds == null || seconds >= 60) return null;
      return minutes * 60 + seconds;
    }
    return int.tryParse(token);
  }
}

String trimNumber(double value) => value == value.roundToDouble()
    ? value.round().toString()
    : value.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');

class SetLog {
  const SetLog({this.kg, this.amount});

  final double? kg;
  final double? amount;
}

class SessionLog {
  const SessionLog({required this.day, required this.sets});

  final DateTime day;
  final List<SetLog> sets;

  double? top(ExerciseKind kind) {
    double? best;
    for (final set in sets) {
      final value = kind.usesWeight ? set.kg : set.amount;
      if (value != null && (best == null || value > best)) best = value;
    }
    return best;
  }

  double volume(ExerciseKind kind) => sets.fold(0, (sum, set) {
    if (set.amount == null) return sum;
    if (!kind.usesWeight) return sum + set.amount!;
    return set.kg == null ? sum : sum + set.kg! * set.amount!;
  });

  String summary(ExerciseKind kind) => sets
      .map((set) {
        if (!kind.usesWeight) {
          return '${trimNumber(set.amount ?? 0)} ${kind.amountUnit}';
        }
        final kg =
            '${trimNumber(Units.fromKg(set.kg ?? 0))} '
            '${Units.weight.label}';
        return set.amount == null ? kg : '$kg × ${trimNumber(set.amount!)}';
      })
      .join(', ');
}

bool shouldAddWeight(ExerciseKind kind, TargetRange target, SessionLog? last) {
  if (!kind.usesWeight || last == null || last.sets.isEmpty) return false;
  return last.sets.every(
    (set) => set.kg != null && (set.amount ?? 0) >= target.max,
  );
}

const defaultWeightStep = 2.5;

double? suggestedWeight(
  ExerciseKind kind,
  TargetRange target,
  SessionLog? last,
  double? step,
) {
  if (!shouldAddWeight(kind, target, last)) return null;
  final top = last!.top(kind);
  if (top == null) return null;
  return top + (step ?? defaultWeightStep);
}

const defaultRestSeconds = 90;

int restSeconds(TargetRange? rest) => rest?.min ?? defaultRestSeconds;

String _grouped(double value) {
  final digits = value.round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

String formatVolume(ExerciseKind kind, double value) => switch (kind) {
  ExerciseKind.weighted =>
    '${_grouped(Units.fromKg(value))} ${Units.weight.label}',
  ExerciseKind.bodyweight => '${_grouped(value)} reps',
  ExerciseKind.isometric =>
    value < 60
        ? '${value.round()} s'
        : '${value ~/ 60} min ${(value % 60).round()} s',
  ExerciseKind.distance =>
    value < 1000
        ? '${value.round()} m'
        : '${(value / 1000).toStringAsFixed(2)} km',
};
