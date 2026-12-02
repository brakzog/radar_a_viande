import 'dart:convert';

import '../models.dart';
import '../settings.dart';
import '../web_client.dart';
import 'source.dart';

/// Lidl France : API JSON du moteur de recherche de lidl.fr (non documentée, sans clé,
/// sans protection anti-robot constatée le 02/12/2026).
/// Offres en magasin de la semaine, valables dans tous les Lidl de France.
///
/// items[].gridbox.data : fullTitle, productId, canonicalUrl, storeStartDate (epoch s),
/// price.price, price.oldPrice, price.discount.percentageDiscount, price.basePrice.text ("1 kg = 28,55")
class LidlSource implements PromoSource {
  @override
  String get name => 'Lidl';

  static const _base = 'https://www.lidl.fr/q/api/search';
  static final _kg = RegExp(r'1\s*kg\s*=\s*(\d+,\d+)');

  @override
  Future<List<Promo>> search(WebClient web, AppSettings settings, LatLon? position) async {
    final out = <String, Promo>{};
    for (final term in ['cote de boeuf', 'côte de bœuf']) {
      final url = '$_base?q=${Uri.encodeComponent(term)}'
          '&locale=fr_FR&assortment=FR&version=v2.0.0&fetchsize=48';
      final json = jsonDecode(await web.get(url, accept: 'application/json')) as Map<String, dynamic>;
      for (final item in (json['items'] as List? ?? const [])) {
        final d = (item as Map)['gridbox']?['data'];
        if (d is! Map) continue;
        final title = (d['fullTitle'] ?? d['title'])?.toString();
        if (title == null || !isCoteDeBoeuf(title)) continue;
        final p = d['price'];
        if (p is! Map) continue;
        final price = toDouble(p['price']);
        if (price == null) continue;
        final discount = p['discount'];
        final oldPrice = toDouble(p['oldPrice']);
        final pct = discount is Map ? (toDouble(discount['percentageDiscount'])?.round() ?? 0) : 0;
        final start = toDouble(d['storeStartDate'])?.toInt();
        final kgText = (p['basePrice'] is Map) ? p['basePrice']['text']?.toString() : null;
        final kg = kgText == null ? null : toDouble(_kg.firstMatch(kgText)?.group(1));
        final id = 'lidl-${d['productId'] ?? title}-${start ?? 0}';
        out[id] = Promo(
          id: id,
          source: name,
          productName: title,
          price: price,
          priceWithoutDiscount: oldPrice,
          isDiscounted: discount != null || oldPrice != null,
          discountLabel: pct > 0 ? '-$pct %' : null,
          pricePerKg: kg,
          date: start == null ? null : 'dès le ${_date(start)}',
          shopName: 'Lidl (tous magasins)',
          url: d['canonicalUrl'] != null ? 'https://www.lidl.fr${d['canonicalUrl']}' : null,
        );
      }
    }
    return out.values.toList();
  }

  static String _date(int epochSeconds) {
    final d = DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}';
  }
}
