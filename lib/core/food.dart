/// 100 g (içeceklerde 100 ml) için değerler ve doğal birimler.
class Food {
  final String id, name, cat, source;
  final List<String> aliases;
  final double kcal, protein, fat, carb;
  final List<(String, double)> units; // ilk birim varsayılan
  final bool treat;
  const Food({required this.id, required this.name, this.cat = '', this.source = 'recipe', this.aliases = const [],
    required this.kcal, this.protein = 0, this.fat = 0, this.carb = 0, this.units = const [], this.treat = false});

  bool get liquid => cat == 'icecek' || cat == 'corba';
  bool get estimated => source == 'ai';

  factory Food.fromJson(Map<String, dynamic> j) => Food(
        id: j['id'], name: j['n'], cat: j['c'] ?? '', source: j['s'] ?? 'recipe',
        aliases: List<String>.from(j['a'] ?? const []),
        kcal: _d(j['k']), protein: _d(j['p']), fat: _d(j['y']), carb: _d(j['h']),
        units: [for (final u in (j['u'] ?? const []) as List) (u[0] as String, _d(u[1]))],
        treat: j['t'] == 1 || j['t'] == true);
  Map<String, dynamic> toJson() => {'id': id, 'n': name, 'c': cat, 's': source, 'a': aliases, 'k': kcal, 'p': protein,
        'y': fat, 'h': carb, 'u': [for (final (n, g) in units) [n, g]], 't': treat ? 1 : 0};
  Food withUnit(String unit, double grams) => Food(id: id, name: name, cat: cat, source: source, aliases: aliases,
      kcal: kcal, protein: protein, fat: fat, carb: carb, treat: treat,
      units: units.any((u) => u.$1 == unit)
          ? [for (final u in units) u.$1 == unit ? (unit, grams) : u]
          : [...units, (unit, grams)]);
}

double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

const gramUnit = 'g';

/// Bir yiyecek ve miktarı. Miktar her zaman seçilen birimle birlikte saklanır.
class Portion {
  final Food food;
  final double qty;
  final String unit;
  final bool unsure; // miktar söylenmedi
  const Portion(this.food, this.qty, this.unit, {this.unsure = false});

  factory Portion.standard(Food f, {bool unsure = true}) => f.units.isEmpty
      ? Portion(f, 100, gramUnit, unsure: unsure)
      : Portion(f, 1, f.units.first.$1, unsure: unsure);

  double get perUnit => unit == gramUnit ? 1 : food.units.firstWhere((u) => u.$1 == unit, orElse: () => (unit, genericUnits[unit] ?? 100)).$2;
  double get grams => qty * perUnit;
  double get kcal => food.kcal * grams / 100;
  double get protein => food.protein * grams / 100;
  double get fat => food.fat * grams / 100;
  double get carb => food.carb * grams / 100;

  Portion copy({Food? food, double? qty, String? unit}) => Portion(food ?? this.food, qty ?? this.qty, unit ?? this.unit);

  /// Birim değişince aynı miktarı korur.
  Portion to(String next) {
    if (next == unit) return this;
    final target = Portion(food, 1, next);
    final q = grams / target.perUnit;
    return Portion(food, next == gramUnit ? q.roundToDouble() : ((q * 4).round() / 4).clamp(.25, 999), next);
  }
}

const genericUnits = <String, double>{
  'adet': 100, 'dilim': 35, 'kaşık': 15, 'tatlı kaşığı': 10, 'çay kaşığı': 5, 'kepçe': 100, 'tabak': 220,
  'kase': 220, 'porsiyon': 200, 'bardak': 200, 'fincan': 70, 'kutu': 330, 'şişe': 330, 'paket': 60, 'avuç': 30,
  'top': 55, 'kare': 6, 'şiş': 80, 'duble': 45, 'kadeh': 150, 'ölçek': 30, 'salkım': 150,
};
