import 'dart:convert';
import 'dart:math';

import '../models.dart';
import '../settings.dart';
import '../web_client.dart';
import 'source.dart';

/// Open Prices (Open Food Facts) : API publique, prix relevés par la communauté.
/// "Côtes de boeuf" dans la taxonomie OFF = en:beef-ribs. Couverture très faible pour l'instant.
class OpenPricesSource implements PromoSource {
  @override
  String get name => 'Open Prices';

  static const _base = 'https://prices.openfoodfacts.org/api/v1/prices';
  static const _rawTags = ['en:beef-ribs', 'en:frozen-beef-ribs', 'en:marbled-beef-ribs'];

  @override
  Future<List<Promo>> search(WebClient web, AppSettings settings, LatLon? position) async {
    if (position == null) return const [];
    final since = DateTime.now().subtract(Duration(days: settings.maxAgeDays));
    final common = {
      'lat': '${position.lat}',
      'lon': '${position.lon}',
      'radius_km': '${settings.radiusKm}',
      'date__gte': '${since.year}-${_two(since.month)}-${_two(since.day)}',
      'currency': 'EUR',
      'order_by': '-date',
      'size': '100',
    };
    final queries = [
      for (final t in _rawTags) {...common, 'category_tag': t},
      {...common, 'product__categories_tags__contains': 'en:beef-ribs'},
    ];
    final out = <String, Promo>{};
    for (final q in queries) {
      final uri = Uri.parse(_base).replace(queryParameters: q);
      final json = jsonDecode(await web.get(uri.toString(), accept: 'application/json')) as Map<String, dynamic>;
      for (final o in (json['items'] as List? ?? const [])) {
        if (o is! Map) continue;
        final loc = o['location'] is Map ? o['location'] as Map : null;
        final product = o['product'] is Map ? o['product'] as Map : null;
        final lat = toDouble(loc?['osm_lat']);
        final lon = toDouble(loc?['osm_lon']);
        final price = toDouble(o['price']);
        if (price == null) continue;
        final id = 'op-${o['id']}';
        out[id] = Promo(
          id: id,
          source: name,
          productName: (product?['product_name'] ?? o['product_name'] ?? 'Côte de bœuf').toString(),
          price: price,
          priceWithoutDiscount: toDouble(o['price_without_discount']),
          isDiscounted: o['price_is_discounted'] == true,
          discountLabel: o['discount_type']?.toString(),
          pricePerKg: o['price_per'] == 'KILOGRAM' ? price : null,
          date: o['date']?.toString(),
          shopName: (loc?['osm_name'] ?? loc?['osm_brand'] ?? 'Magasin inconnu').toString(),
          shopCity: loc?['osm_address_city']?.toString(),
          lat: lat,
          lon: lon,
          distanceKm: (lat != null && lon != null) ? _km(position.lat, position.lon, lat, lon) : null,
        );
      }
    }
    return out.values.toList();
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static double _km(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    double rad(double d) => d * pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLon = rad(lon2 - lon1);
    final a = sin(dLat / 2) * sin(dLat / 2) + cos(rad(lat1)) * cos(rad(lat2)) * sin(dLon / 2) * sin(dLon / 2);
    return 2 * r * asin(sqrt(a));
  }
}
