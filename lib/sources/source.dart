import '../models.dart';
import '../settings.dart';
import '../web_client.dart';

/// Position simplifiée (évite de dépendre de geolocator dans les sources).
class LatLon {
  const LatLon(this.lat, this.lon);
  final double lat;
  final double lon;
}

/// Une source de prix. Chaque source échoue indépendamment des autres.
abstract class PromoSource {
  String get name;
  Future<List<Promo>> search(WebClient web, AppSettings settings, LatLon? position);
}

double? toDouble(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.replaceAll(',', '.'));
  return null;
}
