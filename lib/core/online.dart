import 'dart:convert';
import 'package:http/http.dart' as http;
import 'food.dart';
import 'food_index.dart';

/// Open Food Facts (ODbL). Sadece aranan sözcük ya da barkod gönderilir.
class OpenFoodFacts {
  final http.Client client;
  OpenFoodFacts([http.Client? c]) : client = c ?? http.Client();
  static const _fields = 'code,product_name,product_name_tr,brands,nutriments,serving_quantity';
  static const _headers = {'User-Agent': 'foodlog-app/1.0'};

  Future<List<Food>> search(String q) async {
    final r = await client.get(Uri.https('search.openfoodfacts.org', '/search',
        {'q': q, 'langs': 'tr', 'page_size': '12', 'fields': _fields}), headers: _headers).timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) throw http.ClientException('${r.statusCode}');
    final hits = (jsonDecode(utf8.decode(r.bodyBytes))['hits'] ?? const []) as List;
    final words = fold(q).split(' ').where((w) => w.length > 2);
    return [
      for (final h in hits)
        if (toFood(h) case final f? when words.every((w) => fold(f.name).contains(w.substring(0, w.length > 5 ? 5 : w.length)))) f
    ].take(5).toList();
  }

  /// Ürün yoksa null; bağlantı hatası çağırana gider.
  Future<Food?> barcode(String code) async {
    if (!RegExp(r'^\d{6,14}$').hasMatch(code)) return null;
    final r = await client.get(Uri.https('world.openfoodfacts.org', '/api/v2/product/$code.json', {'fields': _fields}),
        headers: _headers).timeout(const Duration(seconds: 8));
    if (r.statusCode == 404) return null;
    if (r.statusCode != 200) throw http.ClientException('${r.statusCode}');
    final p = jsonDecode(utf8.decode(r.bodyBytes))['product'];
    return p is Map<String, dynamic> ? toFood({...p, 'code': code}) : null;
  }

  static Food? toFood(Map<String, dynamic> p) {
    double n(String k) => (num.tryParse('${(p['nutriments'] ?? const {})[k]}') ?? -1).toDouble();
    String s(Object? v) => (v is List ? v.join(', ') : '${v ?? ''}').trim();
    final name = s(p['product_name_tr']).isNotEmpty ? s(p['product_name_tr']) : s(p['product_name']);
    var k = n('energy-kcal_100g');
    if (k < 0 && n('energy_100g') >= 0) k = n('energy_100g') / 4.184;
    if (name.isEmpty || k < 0 || k > 902) return null;
    final brand = s(p['brands']).split(',').first.trim().replaceFirst(RegExp(r'^[a-z]{2}:'), '');
    final full = brand.isEmpty || fold(name).contains(fold(brand)) ? name : '$brand $name';
    final serving = double.tryParse('${p['serving_quantity']}') ?? 0;
    double c(double v) => v.clamp(0, 100);
    return Food(id: 'off-${p['code']}', name: full, cat: 'marka', source: 'off', aliases: [fold(full)], kcal: k,
        protein: c(n('proteins_100g')), fat: c(n('fat_100g')), carb: c(n('carbohydrates_100g')),
        units: [if (serving > 0 && serving < 1000) ('porsiyon', serving)]);
  }
}
