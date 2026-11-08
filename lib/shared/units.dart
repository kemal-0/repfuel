enum WeightUnit {
  kg('kg', 1),
  lb('lb', 0.45359237);

  const WeightUnit(this.label, this.kilograms);

  final String label;
  final double kilograms;
}

enum LengthUnit {
  cm('cm', 1),
  inch('in', 2.54);

  const LengthUnit(this.label, this.centimetres);

  final String label;
  final double centimetres;
}

class Units {
  Units._();

  static WeightUnit weight = WeightUnit.kg;
  static LengthUnit length = LengthUnit.cm;

  static double fromKg(double kg) => kg / weight.kilograms;
  static double toKg(double value) => value * weight.kilograms;
  static double fromCm(double cm) => cm / length.centimetres;
  static double toCm(double value) => value * length.centimetres;
}
