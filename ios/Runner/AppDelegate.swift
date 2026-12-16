import FirebaseCore
import FirebaseMessaging
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Canal com o Dart para o toque numa notificação de push (ver NotificationService).
  private var pushChannel: FlutterMethodChannel?
  private static let pendingPushKey = "editai_pending_push_tap"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // O app recebe o toque e a chegada das notificações aqui (o plugin do
    // Firebase não recebe com o app em cenas).
    UNUserNotificationCenter.current().delegate = self
    application.registerForRemoteNotifications()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "EditaiPushTap") else { return }
    let channel = FlutterMethodChannel(name: "editai/push_tap", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      // O Dart pergunta ao abrir e ao voltar para o app: "tocaram numa notificação?"
      if call.method == "takePendingTap" {
        let defaults = UserDefaults.standard
        let data = defaults.dictionary(forKey: AppDelegate.pendingPushKey)
        defaults.removeObject(forKey: AppDelegate.pendingPushKey)
        result(data)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    pushChannel = channel
  }

  // Com o app em cenas (FlutterSceneDelegate + motor implícito), o plugin do
  // Firebase Messaging não recebe o token do APNs: o aparelho nunca ganhava
  // token de push e as notificações de "edição pronta" não chegavam no iPhone.
  // Repassa o token aqui. O tipo (sandbox/produção) é detectado pelo perfil.
  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    deliverApnsToken(deviceToken, attempt: 0)
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  /// O Firebase só é configurado quando o Dart chama initializeApp; se o token
  /// chegar antes, tenta de novo a cada segundo (até 30 s).
  private func deliverApnsToken(_ token: Data, attempt: Int) {
    if FirebaseApp.app() != nil {
      Messaging.messaging().apnsToken = token
      return
    }
    guard attempt < 30 else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
      self?.deliverApnsToken(token, attempt: attempt + 1)
    }
  }

  // Notificação chegando com o app aberto: mostra o aviso no topo normalmente.
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list, .sound, .badge])
  }

  // Toque na notificação (app aberto, em segundo plano ou fechado): guarda os
  // dados (rota e edição) para o Dart abrir a imagem editada.
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    var data: [String: String] = [:]
    for (key, value) in response.notification.request.content.userInfo {
      if let k = key as? String, let v = value as? String { data[k] = v }
    }
    if !data.isEmpty {
      UserDefaults.standard.set(data, forKey: AppDelegate.pendingPushKey)
      pushChannel?.invokeMethod("tapped", arguments: nil)
    }
    completionHandler()
  }
}
