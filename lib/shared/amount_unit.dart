enum FoodBasis {
  grams('g'),
  millilitres('ml');

  const FoodBasis(this.label);

  final String label;

  static FoodBasis parse(Object? value) =>
      value == 'ml' ? FoodBasis.millilitres : FoodBasis.grams;

  String get wire => this == FoodBasis.millilitres ? 'ml' : 'g';
}

const cupMillilitres = 250.0;

enum AmountUnit {
  grams('g', 1),
  ounces('oz', 28.349523125),
  millilitres('ml', 1),
  litres('L', 1000),
  fluidOunces('fl oz', 29.5735295625),
  cups('cup', cupMillilitres),
  tablespoons('tbsp', 15),
  teaspoons('tsp', 5),
  pieces('pieces', 0);

  const AmountUnit(this.label, this.factor);

  final String label;
  final double factor;

  String labelFor(double amount) =>
      this == pieces && amount == 1 ? 'piece' : label;

  bool get isSpoonOrCup =>
      this == cups || this == tablespoons || this == teaspoons;

  static AmountUnit? parse(Object? value) =>
      AmountUnit.values.where((unit) => unit.name == value).firstOrNull;

  static List<AmountUnit> forBasis(FoodBasis basis, {double? cupGrams}) =>
      basis == FoodBasis.grams
      ? [
          AmountUnit.grams,
          AmountUnit.ounces,
          if (cupGrams != null && cupGrams > 0) ...[
            AmountUnit.cups,
            AmountUnit.tablespoons,
            AmountUnit.teaspoons,
          ],
          AmountUnit.pieces,
        ]
      : const [
          AmountUnit.millilitres,
          AmountUnit.litres,
          AmountUnit.fluidOunces,
          AmountUnit.cups,
          AmountUnit.tablespoons,
          AmountUnit.teaspoons,
          AmountUnit.pieces,
        ];

  double _scale({double? pieceSize, double? cupGrams}) {
    if (this == AmountUnit.pieces) return pieceSize ?? 0;
    if (isSpoonOrCup && cupGrams != null) {
      return cupGrams * factor / cupMillilitres;
    }
    return factor;
  }

  double toBase(double amount, {double? pieceSize, double? cupGrams}) =>
      amount * _scale(pieceSize: pieceSize, cupGrams: cupGrams);

  double fromBase(double base, {double? pieceSize, double? cupGrams}) {
    final scale = _scale(pieceSize: pieceSize, cupGrams: cupGrams);
    return scale <= 0 ? 0 : base / scale;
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
