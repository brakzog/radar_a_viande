import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import 'checker.dart';
import 'models.dart';
import 'settings.dart';
import 'sources/source.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Scheduler.init();
  await Notifier.init(onTap: (r) => openUrl(r.payload));
  // Appli lancée par un tap sur une notification
  final launch = await Notifier.plugin.getNotificationAppLaunchDetails();
  if (launch?.didNotificationLaunchApp ?? false) {
    openUrl(launch?.notificationResponse?.payload);
  }
  runApp(const RadarApp());
}

Future<void> openUrl(String? url) async {
  if (url == null || url.isEmpty) return;
  await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

class RadarApp extends StatelessWidget {
  const RadarApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Radar à viande',
        theme: ThemeData(colorSchemeSeed: const Color(0xFFB3261E), useMaterial3: true),
        home: const HomePage(),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  AppSettings? s;
  List<Promo> results = [];
  String status = '';
  bool busy = false;
  late final TextEditingController uStoresCtrl;

  @override
  void initState() {
    super.initState();
    uStoresCtrl = TextEditingController();
    AppSettings.load().then((v) => setState(() {
          s = v;
          uStoresCtrl.text = v.uStores.join(', ');
        }));
    Notifier.requestPermission();
  }

  @override
  void dispose() {
    uStoresCtrl.dispose();
    super.dispose();
  }

  /// Position actuelle (seulement pour Open Prices), mémorisée pour la tâche de fond.
  Future<LatLon?> _position() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return s!.lastPosition;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        return s!.lastPosition;
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final pos = LatLon(p.latitude, p.longitude);
      await s!.savePosition(pos);
      return pos;
    } catch (_) {
      return s!.lastPosition;
    }
  }

  Future<void> _checkNow() async {
    setState(() {
      busy = true;
      status = 'Recherche…';
    });
    final pos = s!.needsPosition ? await _position() : null;
    final r = await runAllSources(s!, pos);
    final n = r.promos.where(s!.matches).length;
    setState(() {
      busy = false;
      results = r.promos;
      status = '${r.promos.length} prix de côte de bœuf trouvés, dont $n en promo ou sous le seuil'
          '${r.errors.entries.map((e) => '\n${e.key} : ${e.value}').join()}';
    });
  }

  Future<void> _toggleAuto(bool v) async {
    setState(() => s!.enabled = v);
    if (v) {
      if (s!.needsPosition) await _position(); // mémorise une position pour la tâche de fond
      await Scheduler.schedule(s!.intervalHours);
    } else {
      await Scheduler.cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = s;
    if (st == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final seuil = st.maxPricePerKg;
    return Scaffold(
      appBar: AppBar(title: const Text('Radar à viande')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Sources', style: Theme.of(context).textTheme.titleMedium),
          SwitchListTile(
            title: const Text('Lidl'),
            subtitle: const Text('Offres nationales en magasin'),
            value: st.lidl,
            onChanged: (v) => setState(() => st.lidl = v),
          ),
          SwitchListTile(
            title: const Text('Système U'),
            subtitle: const Text('Prix du drive de tes magasins'),
            value: st.systemeU,
            onChanged: (v) => setState(() => st.systemeU = v),
          ),
          if (st.systemeU) ...[
            SwitchListTile(
              title: const Text('Trouver les U autour de moi'),
              subtitle: Text(
                st.uAuto
                    ? (st.uAutoCache.isEmpty
                        ? 'Dans le rayon de ${st.radiusKm} km, détection à la prochaine vérification'
                        : st.uAutoCache
                            .map((u) => '${u.name} (${u.distanceKm.toStringAsFixed(1).replaceAll('.', ',')} km)')
                            .join('\n'))
                    : 'Désactivé : seulement les magasins ajoutés à la main',
              ),
              value: st.uAuto,
              onChanged: (v) => setState(() => st.uAuto = v),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: uStoresCtrl,
                decoration: const InputDecoration(
                  labelText: 'Magasins U en plus (optionnel, fin de l\'URL coursesu.com)',
                ),
                onChanged: (v) => st.uStores = v.split(',').map((e) => e.trim()).toList(),
              ),
            ),
          ],
          SwitchListTile(
            title: const Text('Open Prices'),
            subtitle: const Text('Prix relevés par la communauté, autour de toi (GPS)'),
            value: st.openPrices,
            onChanged: (v) => setState(() => st.openPrices = v),
          ),
          const Divider(),
          SwitchListTile(
            title: const Text('Surveillance automatique'),
            subtitle: const Text('iOS : fréquence décidée par le système'),
            value: st.enabled,
            onChanged: _toggleAuto,
          ),
          _slider(
            seuil == 0 ? 'Seuil bon prix : désactivé (promos seulement)' : 'Alerter aussi sous $seuil €/kg',
            seuil.toDouble(), 0, 80,
            (v) => st.maxPricePerKg = v.round(),
          ),
          _slider('Vérifier toutes les ${st.intervalHours} h', st.intervalHours.toDouble(), 1, 24,
              (v) => st.intervalHours = v.round(),
              onEnd: (_) => st.enabled ? Scheduler.schedule(st.intervalHours) : null),
          if (st.needsPosition)
            _slider('Rayon de recherche : ${st.radiusKm} km', st.radiusKm.toDouble(), 1, 30,
                (v) => st.radiusKm = v.round()),
          if (st.openPrices) ...[
            _slider('Open Prices : relevés depuis ${st.maxAgeDays} jours max', st.maxAgeDays.toDouble(), 1, 30,
                (v) => st.maxAgeDays = v.round()),
          ],
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: busy ? null : _checkNow,
            icon: busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.radar),
            label: const Text('Vérifier maintenant'),
          ),
          const SizedBox(height: 8),
          Text(
            status + (st.lastCheck != null ? '\nDernière vérif auto : ${st.lastCheck}' : ''),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final p in results) _PromoCard(p, highlight: st.matches(p)),
        ],
      ),
    );
  }

  Widget _slider(String label, double value, double min, double max, void Function(double) onChanged,
          {void Function(double)? onEnd}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(left: 16, top: 8), child: Text(label)),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: (max - min).round(),
            onChanged: (v) => setState(() => onChanged(v)),
            onChangeEnd: onEnd,
          ),
        ],
      );
}

class _PromoCard extends StatelessWidget {
  const _PromoCard(this.p, {required this.highlight});
  final Promo p;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: highlight ? cs.primaryContainer : null,
      child: ListTile(
        onTap: p.url != null ? () => openUrl(p.url) : null,
        title: Text(
          '${p.isDiscounted ? 'PROMO ${p.discountLabel ?? ''} · ' : ''}${p.priceLabel}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text([p.productName, '${p.source} · ${p.placeLabel}', if (p.date != null) p.date!].join('\n')),
        isThreeLine: true,
      ),
    );
  }
}
