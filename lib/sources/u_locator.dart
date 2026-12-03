import 'dart:convert';
import 'dart:math';

import '../web_client.dart';
import 'source.dart';

/// Un magasin U dont la page drive coursesu.com a été trouvée.
class UStore {
  const UStore(this.slug, this.name, this.distanceKm);
  final String slug;
  final String name;
  final double distanceKm;

  Map<String, dynamic> toJson() => {'slug': slug, 'name': name, 'km': distanceKm};
  static UStore fromJson(Map<String, dynamic> j) =>
      UStore(j['slug'] as String, j['name'] as String, (j['km'] as num).toDouble());
}

/// Trouve les magasins U autour d'une position, sans liste à tenir à jour :
///  1. OpenStreetMap (API Overpass, publique, sans clé) donne les Super U / Hyper U / U Express du rayon,
///     avec nom, ville et coordonnées.
///  2. Le site U n'a pas d'API de magasins accessible : on déduit les adresses drive probables
///     (format constaté : drive-superu-saintraphael, drive-hyperu-lesarcs, drive-superu-fayence)
///     et on ne garde que celles où coursesu.com renvoie bien une page « Drive ... ».
///
/// Non vérifié depuis un vrai appareil au moment de l'écriture : si un magasin manque,
/// l'ajouter à la main dans « Magasins U en plus ».
class ULocator {
  static const _overpass = 'https://overpass-api.de/api/interpreter';
  static const _base = 'https://www.coursesu.com';

  Future<List<UStore>> find(WebClient web, LatLon pos, int radiusKm) async {
    final r = radiusKm * 1000;
    final around = 'around:$r,${pos.lat},${pos.lon}';
    final query = '[out:json][timeout:25];('
        'nwr($around)["shop"="supermarket"]["brand"~"^(Super U|Hyper U|U Express)\$",i];'
        'nwr($around)["shop"="supermarket"]["name"~"^(Super U|Hyper U|U Express)",i];'
        ');out center tags;';
    final url = '$_overpass?data=${Uri.encodeQueryComponent(query)}';
    final json = jsonDecode(await web.get(url, accept: 'application/json')) as Map<String, dynamic>;

    final found = <String, UStore>{};
    for (final e in (json['elements'] as List? ?? const [])) {
      if (e is! Map) continue;
      final tags = (e['tags'] as Map?) ?? const {};
      final lat = toDouble(e['lat'] ?? (e['center'] is Map ? e['center']['lat'] : null));
      final lon = toDouble(e['lon'] ?? (e['center'] is Map ? e['center']['lon'] : null));
      if (lat == null || lon == null) continue;
      final name = (tags['name'] ?? tags['brand'] ?? '').toString();
      final type = _type('${tags['brand'] ?? ''} $name');
      if (type == null) continue;
      final city = (tags['addr:city'] ?? _cityFromName(name) ?? '').toString();
      if (city.isEmpty) continue;

      for (final slug in _candidates(type, city)) {
        if (found.containsKey(slug)) break;
        if (await _exists(web, slug)) {
          found[slug] = UStore(slug, name.isNotEmpty ? name : '$type $city', _km(pos, lat, lon));
          break;
        }
      }
    }
    final list = found.values.toList()..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return list;
  }

  /// "superu" / "hyperu" / "uexpress" depuis la marque ou le nom OSM.
  static String? _type(String s) {
    final l = s.toLowerCase();
    if (l.contains('hyper u')) return 'hyperu';
    if (l.contains('super u')) return 'superu';
    if (l.contains('u express')) return 'uexpress';
    return null;
  }

  /// "Super U Saint-Raphaël" -> "Saint-Raphaël"
  static String? _cityFromName(String name) {
    final m = RegExp(r'^(?:super|hyper)\s+u\s+|^u\s+express\s+', caseSensitive: false).firstMatch(name);
    if (m == null) return null;
    final rest = name.substring(m.end).trim();
    return rest.isEmpty ? null : rest;
  }

  /// Variantes d'adresse drive pour une ville : forme complète, puis forme courte
  /// ("Les Arcs-sur-Argens" -> lesarcssurargens, puis lesarcs).
  static List<String> _candidates(String type, String city) {
    final words = _ascii(city).toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    final variants = <String>{words.join()};
    const cut = {'sur', 'en', 'de', 'des', 'du', 'la', 'le', 'les', 'lez', 'les', 'sous'};
    for (var i = 1; i < words.length; i++) {
      if (cut.contains(words[i])) {
        variants.add(words.sublist(0, i).join());
        break;
      }
    }
    if (words.first == 'saint' || words.first == 'sainte') {
      variants.add((words.first == 'saint' ? 'st' : 'ste') + words.sublist(1).join());
    }
    return [for (final v in variants) 'drive-$type-$v'];
  }

  /// La page existe si coursesu.com répond 200 sur cette adresse (sans renvoi ailleurs)
  /// avec un titre de page drive.
  static Future<bool> _exists(WebClient web, String slug) async {
    try {
      final r = await web.fetch('$_base/$slug', accept: 'text/html');
      if (r.status != 200) return false;
      if (r.finalUri.path.replaceAll('/', '').toLowerCase() != slug) return false;
      final title = RegExp(r'<title>([^<]*)</title>', caseSensitive: false).firstMatch(r.body)?.group(1) ?? '';
      // Page magasin : "Drive ST RAPHAEL - ..." / "Drive LES ARCS SUR ARGENS - ...".
      // L'accueil générique ("Drive, Courses en ligne ...") ne doit pas compter.
      return title.trim().startsWith('Drive ');
    } catch (_) {
      return false;
    }
  }

  static String _ascii(String s) {
    const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæÀÂÄÁÃÅÇÉÈÊËÍÌÎÏÑÓÒÔÖÕÚÙÛÜÝŒÆ';
    const to = 'aaaaaaceeeeiiiinooooouuuuyyoaAAAAAACEEEEIIIINOOOOOUUUUYOA';
    final b = StringBuffer();
    for (final ch in s.split('')) {
      final i = from.indexOf(ch);
      b.write(i >= 0 ? to[i] : ch);
    }
    return b.toString();
  }

  static double _km(LatLon p, double lat, double lon) {
    double rad(double d) => d * pi / 180;
    final dLat = rad(lat - p.lat);
    final dLon = rad(lon - p.lon);
    final a = sin(dLat / 2) * sin(dLat / 2) + cos(rad(p.lat)) * cos(rad(lat)) * sin(dLon / 2) * sin(dLon / 2);
    return 2 * 6371 * asin(sqrt(a));
  }
}
