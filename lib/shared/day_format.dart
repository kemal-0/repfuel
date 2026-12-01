const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatDay(DateTime day) {
  final label = '${_months[day.month - 1]} ${day.day}';
  return day.year == DateTime.now().year ? label : '$label, ${day.year}';
}
