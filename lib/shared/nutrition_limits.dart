const maxCaloriesPer100g = 900.0;

const kilojoulesPerKilocalorie = 4.184;

bool isImplausibleEnergy(double caloriesPer100g) =>
    caloriesPer100g > maxCaloriesPer100g;

double kilojoulesToKilocalories(double kilojoules) =>
    kilojoules / kilojoulesPerKilocalorie;
