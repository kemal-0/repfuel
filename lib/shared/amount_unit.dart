enum FoodBasis {
  grams('g'),
  millilitres('ml');

  const FoodBasis(this.label);

  final String label;

  static FoodBasis parse(Object? value) =>
      value == 'ml' ? FoodBasis.millilitres : FoodBasis.grams;

  String get wire => this == FoodBasis.millilitres ? 'ml' : 'g';
}

enum AmountUnit {
  grams('g', 1),
  ounces('oz', 28.349523125),
  millilitres('ml', 1),
  litres('L', 1000),
  fluidOunces('fl oz', 29.5735295625),
  pieces('pieces', 0);

  const AmountUnit(this.label, this.factor);

  final String label;
  final double factor;

  static AmountUnit? parse(Object? value) =>
      AmountUnit.values.where((unit) => unit.name == value).firstOrNull;

  static List<AmountUnit> forBasis(FoodBasis basis) => basis == FoodBasis.grams
      ? const [AmountUnit.grams, AmountUnit.ounces, AmountUnit.pieces]
      : const [
          AmountUnit.millilitres,
          AmountUnit.litres,
          AmountUnit.fluidOunces,
          AmountUnit.pieces,
        ];

  double toBase(double amount, {double? pieceSize}) =>
      this == AmountUnit.pieces ? amount * (pieceSize ?? 0) : amount * factor;

  double fromBase(double base, {double? pieceSize}) {
    if (this == AmountUnit.pieces) {
      return pieceSize == null || pieceSize <= 0 ? 0 : base / pieceSize;
    }
    return base / factor;
  }
}

class Per100 {
  const Per100({
    required this.calories,
    this.protein = 0,
    this.carbs = 0,
    this.fat = 0,
  });

  final double calories;
  final double protein;
  final double carbs;
  final double fat;
}

double per100From(double value, double reference) =>
    reference <= 0 ? 0 : value * 100 / reference;
