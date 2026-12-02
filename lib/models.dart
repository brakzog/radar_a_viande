/// Un prix de côte de bœuf trouvé dans une source.
class Promo {
  const Promo({
    required this.id,
    required this.source,
    required this.productName,
    required this.price,
    required this.isDiscounted,
    required this.shopName,
    this.priceWithoutDiscount,
    this.discountLabel,
    this.pricePerKg,
    this.date,
    this.shopCity,
    this.lat,
    this.lon,
    this.distanceKm,
    this.url,
  });

  /// Unique par source : sert à ne notifier qu'une fois.
  final String id;
  final String source;
  final String productName;
  final double price;
  final double? priceWithoutDiscount;
  final bool isDiscounted;
  final String? discountLabel;
  final double? pricePerKg;
  final String? date;
  final String shopName;
  final String? shopCity;
  final double? lat;
  final double? lon;
  final double? distanceKm;
  final String? url;

  String get priceLabel {
    final before = priceWithoutDiscount != null ? ' (au lieu de ${euro(priceWithoutDiscount!)})' : '';
    final kg = pricePerKg != null ? ' · ${euro(pricePerKg!)} €/kg' : '';
    return '${euro(price)} €$before$kg';
  }

  String get placeLabel {
    final city = shopCity != null ? ', $shopCity' : '';
    final dist = distanceKm != null ? ' · ${distanceKm!.toStringAsFixed(1).replaceAll('.', ',')} km' : '';
    return '$shopName$city$dist';
  }
}

String euro(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

/// "côte de bœuf", "Cote de boeuf", "Côte avec os de boeuf"...
final _coteDeBoeuf = RegExp(r'c[oô]te\s+(de\s+|avec\s+os\s+de\s+)b(oe|œ)uf', caseSensitive: false);

/// Exclut les chips "saveur côte de bœuf", le haché de basse côte, etc.
final _exclusions = RegExp(r'chips|saveur|ar[oô]me|sauce|hach[ée]', caseSensitive: false);

bool isCoteDeBoeuf(String name) => _coteDeBoeuf.hasMatch(name) && !_exclusions.hasMatch(name);
