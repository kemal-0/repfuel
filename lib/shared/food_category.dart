enum FoodCategory {
  fruit('Fruit', '🍎'),
  vegetable('Vegetable', '🥦'),
  grain('Grains & pasta', '🌾'),
  bread('Bread & bakery', '🍞'),
  legume('Legumes', '🫘'),
  nuts('Nuts & seeds', '🥜'),
  dairy('Dairy', '🧀'),
  egg('Eggs', '🥚'),
  meat('Meat', '🥩'),
  poultry('Poultry', '🍗'),
  fish('Fish & seafood', '🐟'),
  fat('Oils & fats', '🫒'),
  sweet('Sweets & chocolate', '🍫'),
  snack('Snacks', '🍿'),
  drink('Drinks', '🥤'),
  sauce('Sauces & spices', '🧂'),
  dish('Dishes', '🍲'),
  supplement('Supplements', '💊'),
  other('Other', '🍽️');

  const FoodCategory(this.label, this.emoji);

  final String label;
  final String emoji;

  static FoodCategory? parse(Object? value) => FoodCategory.values
      .where((category) => category.name == value)
      .firstOrNull;

  static List<String> get wireNames => [for (final c in values) c.name];
}
