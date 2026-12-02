import Flutter
import UIKit
import UserNotifications
import flutter_local_notifications
import workmanager_apple

// Base : template Flutter (cycle de vie UIScene) + reglages demandes par
// flutter_local_notifications et workmanager pour fonctionner en tache de fond.
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Affiche les notifications meme appli ouverte
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate

    // Doit etre appele avant la fin du lancement (BGTaskScheduler)
    WorkmanagerPlugin.registerLaunchHandlers()
    // Rend les plugins (shared_preferences, notifications...) disponibles dans la tache de fond
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
