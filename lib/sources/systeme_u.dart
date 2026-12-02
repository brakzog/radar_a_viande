import 'dart:convert';

import '../models.dart';
import '../settings.dart';
import '../web_client.dart';
import 'source.dart';

/// Système U (coursesu.com). Pas d'API publique : on lit la page de recherche HTML.
/// Chaque produit est un <li class="grid-tile" data-tc-product-tile="{json échappé}">
///  - name, price, id, promotion.type ("unknown" si pas de promo, sinon un code, ex. "PXPRO")
///  - le HTML de la tuile contient "800 g environ" et "28 euros 90 le kilogramme"
///
/// Le magasin est mémorisé en session (cookie storeId) après visite de https://www.coursesu.com/<slug>.
/// Slugs vérifiés le 02/12/2026 :
///  - drive-hyperu-lesarcs       Hyper U Les Arcs-sur-Argens (vend la côte de bœuf boucherie)
///  - drive-superu-saintraphael  Super U Saint-Raphaël
///  - drive-superu-fayence       Super U Fayence
class SystemeUSource implements PromoSource {
  @override
  String get name => 'Système U';

  static const _base = 'https://www.coursesu.com';
  static final _tile = RegExp(r'data-tc-product-tile="([^"]+)"');
  static final _kg = RegExp(r'(\d+) euros (\d+)(?: centimes)? le kilogramme');
  static final _poids = RegExp(r'(\d+)\s*g\s+environ', caseSensitive: false);

  @override
  Future<List<Promo>> search(WebClient web, AppSettings settings, LatLon? position) async {
    final out = <String, Promo>{};
    for (final slug in settings.uStores) {
      await web.get('$_base/$slug', accept: 'text/html'); // fixe le magasin en session
      final html = await web.get('$_base/recherche?q=cote+de+boeuf&sz=48', accept: 'text/html');
      final shop = _shopName(slug);
      final matches = _tile.allMatches(html).toList();
      for (var i = 0; i < matches.length; i++) {
        final m = matches[i];
        final end = i + 1 < matches.length ? matches[i + 1].start : html.length;
        final tileHtml = html.substring(m.end, end);
        Map<String, dynamic> j;
        try {
          j = jsonDecode(_unescape(m.group(1)!)) as Map<String, dynamic>;
        } catch (_) {
          continue;
        }
        final pname = j['name']?.toString();
        if (pname == null || !isCoteDeBoeuf(pname)) continue;
        final price = toDouble(j['price']); // "unknown" si aucun magasin choisi
        if (price == null) continue;
        final promoType = (j['promotion'] is Map) ? j['promotion']['type']?.toString() : null;
        final promo = (promoType != null && promoType != 'unknown') ? promoType : null;
        final discount = (j['discount']?.toString().isNotEmpty ?? false) ? j['discount'].toString() : null;
        final kgMatch = _kg.firstMatch(tileHtml);
        final grams = toDouble(_poids.firstMatch(tileHtml)?.group(1));
        final kg = kgMatch != null
            ? toDouble('${kgMatch.group(1)}.${kgMatch.group(2)}')
            : (grams != null && grams > 0 ? price / grams * 1000 : null);
        final id = 'u-$slug-${j['id']}-${promo ?? 'std'}-$price';
        out[id] = Promo(
          id: id,
          source: name,
          productName: pname,
          price: price,
          isDiscounted: promo != null || discount != null,
          discountLabel: discount ?? promo,
          pricePerKg: kg,
          shopName: shop,
          url: '$_base/$slug',
        );
      }
    }
    return out.values.toList();
  }

  static String _shopName(String slug) => slug
      .replaceFirst('drive-', '')
      .replaceFirst('hyperu-', 'Hyper U ')
      .replaceFirst('superu-', 'Super U ')
      .replaceFirst('uexpress-', 'U Express ');

  static String _unescape(String s) => s
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');
}
