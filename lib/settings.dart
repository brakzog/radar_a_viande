import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'sources/lidl.dart';
import 'sources/open_prices.dart';
import 'sources/source.dart';
import 'sources/systeme_u.dart';

/// Réglages + mémoire des promos déjà notifiées.
class AppSettings {
  AppSettings._(this._p);
  final SharedPreferences _p;

  /// Recharge depuis le disque : la tâche de fond tourne dans un autre isolate.
  static Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    return AppSettings._(p);
  }

  bool get enabled => _p.getBool('enabled') ?? false;
  set enabled(bool v) => _p.setBool('enabled', v);

  bool get lidl => _p.getBool('src_lidl') ?? true;
  set lidl(bool v) => _p.setBool('src_lidl', v);

  bool get systemeU => _p.getBool('src_u') ?? true;
  set systemeU(bool v) => _p.setBool('src_u', v);

  bool get openPrices => _p.getBool('src_op') ?? true;
  set openPrices(bool v) => _p.setBool('src_op', v);

  /// Slugs coursesu.com, ex. "drive-hyperu-lesarcs".
  List<String> get uStores =>
      (_p.getString('u_stores') ?? 'drive-hyperu-lesarcs,drive-superu-saintraphael')
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
  set uStores(List<String> v) => _p.setString('u_stores', v.join(','));

  /// Seuil "bon prix" en €/kg (0 = désactivé) : alerte même sans promo déclarée.
  int get maxPricePerKg => _p.getInt('max_kg') ?? 0;
  set maxPricePerKg(int v) => _p.setInt('max_kg', v);

  int get radiusKm => _p.getInt('radius_km') ?? 10;
  set radiusKm(int v) => _p.setInt('radius_km', v);

  int get maxAgeDays => _p.getInt('max_age_days') ?? 7;
  set maxAgeDays(int v) => _p.setInt('max_age_days', v);

  int get intervalHours => _p.getInt('interval_h') ?? 6;
  set intervalHours(int v) => _p.setInt('interval_h', v);

  String? get lastCheck => _p.getString('last_check');
  set lastCheck(String? v) => v == null ? _p.remove('last_check') : _p.setString('last_check', v);

  /// Dernière position connue (prise app ouverte) : la tâche de fond n'a pas besoin du GPS.
  LatLon? get lastPosition {
    final lat = _p.getDouble('pos_lat');
    final lon = _p.getDouble('pos_lon');
    return (lat != null && lon != null) ? LatLon(lat, lon) : null;
  }

  Future<void> savePosition(LatLon p) async {
    await _p.setDouble('pos_lat', p.lat);
    await _p.setDouble('pos_lon', p.lon);
  }

  List<PromoSource> sources() => [
        if (lidl) LidlSource(),
        if (systemeU) SystemeUSource(),
        if (openPrices) OpenPricesSource(),
      ];

  bool isNew(String id) => !(_p.getStringList('notified') ?? const []).contains(id);

  Future<void> markNotified(Iterable<String> ids) async {
    if (ids.isEmpty) return;
    final list = [...(_p.getStringList('notified') ?? const <String>[]), ...ids];
    final kept = list.length > 500 ? list.sublist(list.length - 500) : list;
    await _p.setStringList('notified', kept);
  }

  /// Intéressant = promo déclarée OU prix au kilo sous le seuil.
  bool matches(Promo p) {
    if (p.isDiscounted) return true;
    final seuil = maxPricePerKg;
    return seuil > 0 && p.pricePerKg != null && p.pricePerKg! <= seuil;
  }
}
