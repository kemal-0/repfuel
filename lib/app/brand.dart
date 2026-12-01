import 'package:flutter/material.dart';

class Brand extends ThemeExtension<Brand> {
  const Brand({
    required this.gradient,
    required this.onGradient,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.success,
  });

  final List<Color> gradient;
  final Color onGradient;
  final Color protein;
  final Color carbs;
  final Color fat;
  final Color success;

  static Brand of(BuildContext context) =>
      Theme.of(context).extension<Brand>() ??
      const Brand(
        gradient: [Color(0xFFF2542D), Color(0xFFFF2E7E)],
        onGradient: Colors.white,
        protein: Color(0xFFE5484D),
        carbs: Color(0xFFE09B00),
        fat: Color(0xFF0FA58C),
        success: Color(0xFF1F9D45),
      );

  LinearGradient get linear => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: gradient,
  );

  @override
  Brand copyWith({
    List<Color>? gradient,
    Color? onGradient,
    Color? protein,
    Color? carbs,
    Color? fat,
    Color? success,
  }) => Brand(
    gradient: gradient ?? this.gradient,
    onGradient: onGradient ?? this.onGradient,
    protein: protein ?? this.protein,
    carbs: carbs ?? this.carbs,
    fat: fat ?? this.fat,
    success: success ?? this.success,
  );

  @override
  Brand lerp(Brand? other, double t) {
    if (other == null) return this;
    return Brand(
      gradient: [
        for (var i = 0; i < gradient.length; i++)
          Color.lerp(gradient[i], other.gradient[i], t)!,
      ],
      onGradient: Color.lerp(onGradient, other.onGradient, t)!,
      protein: Color.lerp(protein, other.protein, t)!,
      carbs: Color.lerp(carbs, other.carbs, t)!,
      fat: Color.lerp(fat, other.fat, t)!,
      success: Color.lerp(success, other.success, t)!,
    );
  }
}
