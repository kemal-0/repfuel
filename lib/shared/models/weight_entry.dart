import 'package:custom_tracker/shared/day_key.dart';

class WeightEntry {
  const WeightEntry({this.id, required this.kg, required this.loggedAt});

  factory WeightEntry.fromMap(Map<String, Object?> map) => WeightEntry(
        id: map['id'] as int?,
        kg: (map['kg'] as num).toDouble(),
        loggedAt: DateTime.fromMillisecondsSinceEpoch(map['logged_at'] as int),
      );

  final int? id;
  final double kg;
  final DateTime loggedAt;

  Map<String, Object?> toMap() => {
        'day': dayKey(loggedAt),
        'kg': kg,
        'logged_at': loggedAt.millisecondsSinceEpoch,
      };
}
