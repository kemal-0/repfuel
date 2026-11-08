String mealKey(String name) => name
    .trim()
    .replaceAll('İ', 'i')
    .replaceAll('I', 'i')
    .replaceAll('ı', 'i')
    .toLowerCase();

List<String> uniqueMealNames(Iterable<String> names) {
  final seen = <String>{};
  return [
    for (final name in names)
      if (seen.add(mealKey(name))) name,
  ];
}
