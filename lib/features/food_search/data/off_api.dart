import 'package:custom_tracker/shared/models/food.dart';
import 'package:openfoodfacts/openfoodfacts.dart';

class OffApi {
  const OffApi();

  static const _fields = [
    ProductField.BARCODE,
    ProductField.NAME,
    ProductField.BRANDS,
    ProductField.NUTRIMENTS,
    ProductField.IMAGE_FRONT_SMALL_URL,
  ];

  Future<Food?> byBarcode(String barcode) async {
    final result = await OpenFoodAPIClient.getProductV3(
      ProductQueryConfiguration(
        barcode,
        version: ProductQueryVersion.v3,
        language: OpenFoodFactsLanguage.ENGLISH,
        fields: _fields,
      ),
    );
    final product = result.product;
    return product == null ? null : _toFood(product);
  }

  Food? _toFood(Product product) {
    final nutriments = product.nutriments;
    final kcal = nutriments?.getValue(
      Nutrient.energyKCal,
      PerSize.oneHundredGrams,
    );
    final name = product.productName?.trim();
    if (kcal == null || name == null || name.isEmpty) return null;

    final brands = product.brands?.split(',').first.trim();

    return Food(
      name: name,
      brand: brands == null || brands.isEmpty ? null : brands,
      barcode: product.barcode,
      imageUrl: product.imageFrontSmallUrl,
      caloriesPer100g: kcal,
      proteinPer100g:
          nutriments?.getValue(Nutrient.proteins, PerSize.oneHundredGrams) ?? 0,
      carbsPer100g:
          nutriments?.getValue(
            Nutrient.carbohydrates,
            PerSize.oneHundredGrams,
          ) ??
          0,
      fatPer100g:
          nutriments?.getValue(Nutrient.fat, PerSize.oneHundredGrams) ?? 0,
    );
  }
}
