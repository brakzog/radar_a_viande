import 'dart:io';

// "show" : widgets.dart exporte aussi une classe Constraints, en conflit avec celle de workmanager
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:workmanager/workmanager.dart';

import 'models.dart';
import 'settings.dart';
import 'sources/source.dart';
import 'web_client.dart';

/// Identifiant de la tâche de fond. Sur iOS il doit être identique dans Info.plist
/// (BGTaskSchedulerPermittedIdentifiers) : voir tool/configure_platforms.py.
const kTaskId = 'fr.rosati.radaraviande.check';

class CheckResult {
  const CheckResult(this.promos, this.errors);
  final List<Promo> promos;
  final Map<String, String> errors;
}

/// Interroge toutes les sources actives ; une source en panne n'empêche pas les autres.
Future<CheckResult> runAllSources(AppSettings settings, LatLon? position) async {
  final web = WebClient();
  final promos = <Promo>[];
  final errors = <String, String>{};
  try {
    for (final src in settings.sources()) {
      try {
        promos.addAll(await src.search(web, settings, position));
      } catch (e) {
        errors[src.name] = e.toString();
      }
    }
  } finally {
    web.close();
  }
  promos.sort((a, b) {
    final ka = a.pricePerKg ?? double.infinity;
    final kb = b.pricePerKg ?? double.infinity;
    return ka != kb ? ka.compareTo(kb) : a.price.compareTo(b.price);
  });
  return CheckResult(promos, errors);
}

/// Vérifie et notifie les nouveautés. Utilisé par la tâche de fond.
Future<CheckResult> checkAndNotify() async {
  final settings = await AppSettings.load();
  final result = await runAllSources(settings, settings.lastPosition);
  final fresh = result.promos.where((p) => settings.matches(p) && settings.isNew(p.id)).toList();
  await Notifier.init();
  await Notifier.show(fresh);
  await settings.markNotified(fresh.map((p) => p.id));
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  settings.lastCheck = '${two(now.day)}/${two(now.month)} ${two(now.hour)}:${two(now.minute)}'
      '${result.errors.isEmpty ? '' : ' (erreurs : ${result.errors.keys.join(', ')})'}';
  return result;
}

// ---------------------------------------------------------------------------
// Tâche de fond (workmanager)
// ---------------------------------------------------------------------------

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await checkAndNotify();
      return true;
    } catch (_) {
      return false; // workmanager réessaiera
    }
  });
}

class Scheduler {
  static Future<void> init() => Workmanager().initialize(callbackDispatcher);

  /// Android : WorkManager respecte l'intervalle (min. 15 min).
  /// iOS : BGTaskScheduler, c'est iOS qui décide (souvent quelques fois par jour au mieux).
  static Future<void> schedule(int hours) => Workmanager().registerPeriodicTask(
        kTaskId,
        kTaskId,
        frequency: Duration(hours: hours),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        constraints: Constraints(networkType: NetworkType.connected, requiresBatteryNotLow: true),
      );

  static Future<void> cancel() => Workmanager().cancelByUniqueName(kTaskId);
}

// ---------------------------------------------------------------------------
// Notifications
// ---------------------------------------------------------------------------

class Notifier {
  static final plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> init({void Function(NotificationResponse)? onTap}) async {
    if (_ready && onTap == null) return;
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Les permissions sont demandées depuis l'écran principal, pas en tâche de fond
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: onTap,
    );
    _ready = true;
  }

  static Future<void> requestPermission() async {
    if (Platform.isAndroid) {
      await plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } else if (Platform.isIOS) {
      await plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, sound: true, badge: true);
    }
  }

  static Future<void> show(List<Promo> promos) async {
    for (final p in promos.take(5)) {
      final promo = p.discountLabel != null ? '${p.discountLabel} · ' : '';
      final body = [p.productName, p.placeLabel, if (p.date != null) p.date!].join('\n');
      await plugin.show(
        id: p.id.hashCode & 0x7fffffff,
        title: 'Côte de bœuf ${p.source} : $promo${p.priceLabel}',
        body: p.placeLabel,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'promos_cote_boeuf',
            'Promos côte de bœuf',
            channelDescription: 'Alertes de promotions sur la côte de bœuf',
            importance: Importance.defaultImportance,
            styleInformation: BigTextStyleInformation(body),
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: p.url,
      );
    }
  }
}
