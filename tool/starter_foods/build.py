"""Builds Repfuel's bundled starter food database.

  python tool/starter_foods/build.py --usda <SR Legacy CSV folder>

`seed.csv` lists the foods. Rows with an `fdc_id` take their nutrition from
USDA FoodData Central SR Legacy (public domain); rows without one carry their
own estimates. Writes the gzipped JSON asset and the catalog.
"""

import argparse
import csv
import gzip
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SEED = os.path.join(HERE, 'seed.csv')
ASSET = os.path.join(ROOT, 'assets', 'food_dbs', 'starter.json.gz')
CATALOG = os.path.join(ROOT, 'food_dbs', 'index.json')

DB_ID = 'starter'
DB_NAME = 'World starter foods'
DB_VERSION = 1

CATEGORIES = [
    'fruit', 'vegetable', 'grain', 'bread', 'legume', 'nuts', 'dairy', 'egg',
    'meat', 'poultry', 'fish', 'fat', 'sweet', 'snack', 'drink', 'sauce',
    'dish', 'supplement', 'other',
]
CUP_CATEGORIES = {'fruit', 'vegetable', 'grain', 'legume', 'nuts'}

NUTRIENTS = {
    '1008': 'kcal', '1003': 'protein', '1005': 'carbs', '1004': 'fat',
    '1079': 'fiber_g', '2000': 'sugar_g', '1258': 'sat_fat_g',
    '1093': 'sodium_mg', '1092': 'potassium_mg', '1087': 'calcium_mg',
    '1089': 'iron_mg', '1162': 'vitamin_c_mg', '1062': 'kj',
}
MICROS = [
    'fiber_g', 'sugar_g', 'sat_fat_g', 'sodium_mg', 'potassium_mg',
    'calcium_mg', 'iron_mg', 'vitamin_c_mg',
]


def read_seed():
    with open(SEED, encoding='utf-8-sig', newline='') as handle:
        return list(csv.DictReader(handle))


def number(value):
    value = (value or '').strip()
    return float(value) if value else None


def fail(message):
    print(message, file=sys.stderr)
    sys.exit(1)


def load_usda(folder, ids):
    def rows(name):
        with open(os.path.join(folder, name), encoding='utf-8') as handle:
            yield from csv.DictReader(handle)

    nutrients = {}
    for row in rows('food_nutrient.csv'):
        key = NUTRIENTS.get(row['nutrient_id'])
        if key and row['fdc_id'] in ids:
            nutrients.setdefault(row['fdc_id'], {})[key] = float(row['amount'])
    cup_units = {
        row['id'] for row in rows('measure_unit.csv') if row['name'] == 'cup'
    }
    cups = {}
    for row in rows('food_portion.csv'):
        if row['fdc_id'] not in ids or row['measure_unit_id'] not in cup_units:
            continue
        amount = float(row['amount'] or 1) or 1
        cups.setdefault(row['fdc_id'], float(row['gram_weight']) / amount)
    return nutrients, cups


def rounded(value, digits=1):
    value = round(value, digits)
    return int(value) if value == int(value) else value


def run_build(args):
    seed = read_seed()
    ids = {row['fdc_id'].strip() for row in seed if row['fdc_id'].strip()}
    nutrients, cups = load_usda(args.usda, ids)

    foods = {}
    problems = []
    for line, row in enumerate(seed, 2):
        name = row['name'].strip()
        variant = row['variant'].strip() or None
        category = row['category'].strip()
        basis = row['basis'].strip() or 'g'
        if category not in CATEGORIES:
            problems.append(f'line {line}: unknown category {category}')
        if basis not in ('g', 'ml'):
            problems.append(f'line {line}: unknown basis {basis}')
        fdc = row['fdc_id'].strip()
        if fdc:
            values = nutrients.get(fdc)
            if not values:
                problems.append(f'line {line}: fdc_id {fdc} not in SR Legacy')
                continue
            if 'kcal' not in values and 'kj' in values:
                values['kcal'] = values['kj'] / 4.184
            source = f'usda:{fdc}'
        else:
            values = {
                'kcal': number(row['kcal']),
                'protein': number(row['protein']),
                'carbs': number(row['carbs']),
                'fat': number(row['fat']),
                'fiber_g': number(row['fiber']),
                'sugar_g': number(row['sugar']),
            }
            if values['kcal'] is None:
                problems.append(f'line {line}: no fdc_id and no kcal')
                continue
            source = 'estimate'
        kcal = values.get('kcal') or 0
        macros = [values.get(key) or 0 for key in ('protein', 'carbs', 'fat')]
        if not 0 <= kcal <= 910 or sum(macros) > 105:
            problems.append(f'line {line}: implausible numbers for {name}')
        cup = number(row['cup_g'])
        if cup is None and basis == 'g' and category in CUP_CATEGORIES:
            usda_cup = cups.get(fdc)
            cup = usda_cup * 250 / 236.6 if usda_cup else None
        entry = {
            'variant': variant,
            'kcal': rounded(kcal),
            'protein': rounded(macros[0]),
            'carbs': rounded(macros[1]),
            'fat': rounded(macros[2]),
            'piece_g': number(row['piece_g']),
            'cup_g': rounded(cup, 0) if cup else None,
            'micros': {
                key: rounded(values[key], 1 if key.endswith('_g') else 0)
                for key in MICROS if values.get(key) is not None
            },
            'source': source,
        }
        entry = {key: value for key, value in entry.items()
                 if value not in (None, {})}
        food = foods.get(name)
        if food is None:
            food = foods[name] = {
                'name': name,
                'category': category,
                'basis': basis,
                'cuisine': row['cuisine'].strip() or 'Global',
                'variants': [],
            }
        if any(v.get('variant') == variant for v in food['variants']):
            problems.append(f'line {line}: duplicate {name} / {variant}')
            continue
        food['variants'].append(entry)

    if problems:
        fail('\n'.join(problems))

    payload = {
        'id': DB_ID,
        'name': DB_NAME,
        'version': DB_VERSION,
        'license': 'Nutrition: USDA FoodData Central SR Legacy (public '
                   'domain) and Repfuel estimates.',
        'foods': sorted(foods.values(), key=lambda food: food['name'].lower()),
    }
    os.makedirs(os.path.dirname(ASSET), exist_ok=True)
    raw = json.dumps(payload, ensure_ascii=False, separators=(',', ':'))
    with gzip.GzipFile(ASSET, 'wb', mtime=0) as handle:
        handle.write(raw.encode('utf-8'))

    catalog = {'databases': []}
    if os.path.exists(CATALOG):
        with open(CATALOG, encoding='utf-8') as handle:
            catalog = json.load(handle)
    entry = {
        'id': DB_ID,
        'name': DB_NAME,
        'description': 'Everyday foods and dishes from around the world.',
        'version': DB_VERSION,
        'foods': len(foods),
        'path': 'assets/food_dbs/starter.json.gz',
    }
    others = [db for db in catalog['databases'] if db['id'] != DB_ID]
    catalog['databases'] = [entry, *others]
    os.makedirs(os.path.dirname(CATALOG), exist_ok=True)
    with open(CATALOG, 'w', encoding='utf-8', newline='\n') as handle:
        json.dump(catalog, handle, ensure_ascii=False, indent=2)
        handle.write('\n')

    variants = sum(len(food['variants']) for food in foods.values())
    print(f'{len(foods)} foods, {variants} rows, '
          f'{os.path.getsize(ASSET) // 1024} KB')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--usda', required=True)
    run_build(parser.parse_args())


if __name__ == '__main__':
    main()
