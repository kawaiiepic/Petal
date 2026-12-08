import Flutter
import UIKit
import Network
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var token: String?
  private var registrations = [FlutterResult]()
  private var registrationTimeout: DispatchWorkItem?
  private var pushChannel: FlutterMethodChannel?
  private let pushDelegate = PartyNotificationDelegate()

  override func application(_ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    UNUserNotificationCenter.current().delegate = pushDelegate
    return launched
  }

  override func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
    let next = deviceToken.map { String(format: "%02x", $0) }.joined()
    let changed = token != next
    token = next
    registrationTimeout?.cancel()
    let waiting = registrations
    registrations.removeAll()
    waiting.forEach { $0(registration(next)) }
    if changed && waiting.isEmpty { pushChannel?.invokeMethod("refresh", arguments: nil) }
  }

  override func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
    token = nil
    registrationTimeout?.cancel()
    let waiting = registrations
    registrations.removeAll()
    waiting.forEach { $0(FlutterError(code: "registration", message: error.localizedDescription, details: nil)) }
  }

  private func registration(_ token: String) -> [String: String] {
    #if DEBUG
    return ["token": token, "environment": "sandbox"]
    #else
    return ["token": token, "environment": "production"]
    #endif
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    let center = UNUserNotificationCenter.current()
    let push = FlutterMethodChannel(name: "petal/invite-push", binaryMessenger: messenger)
    pushChannel = push
    pushDelegate.onInvite = { push.invokeMethod("opened", arguments: nil) }
    push.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(nil); return }
      if call.method == "consumeInvite" {
        let store = UserDefaults.standard
        let pending = store.bool(forKey: "petal.openInvite")
        store.removeObject(forKey: "petal.openInvite")
        result(pending)
        return
      }
      guard call.method == "register" else { result(FlutterMethodNotImplemented); return }
      center.requestAuthorization(options: [.alert, .sound]) { granted, error in
        DispatchQueue.main.async {
          if let error {
            result(FlutterError(code: "authorization", message: error.localizedDescription, details: nil))
            return
          }
          guard granted else {
            result(FlutterError(code: "denied", message: "Allow notifications for Petal in iOS Settings.", details: nil))
            return
          }
          if let token = self.token { result(self.registration(token)); return }
          self.registrations.append(result)
          guard self.registrations.count == 1 else { return }
          let timeout = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let waiting = self.registrations
            self.registrations.removeAll()
            waiting.forEach { $0(FlutterError(code: "timeout", message: "Apple did not return a device token. Check your connection and try again.", details: nil)) }
          }
          self.registrationTimeout = timeout
          DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: timeout)
          UIApplication.shared.registerForRemoteNotifications()
        }
      }
    }
    FlutterMethodChannel(name: "petal/release-alerts", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        if call.method == "authorize" {
          center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { result(granted) }
          }
          return
        }
        guard call.method == "schedule", let rows = call.arguments as? [[String: Any]] else {
          result(FlutterMethodNotImplemented)
          return
        }
        let store = UserDefaults.standard
        let key = "petal.releaseAlertIDs"
        let old = store.stringArray(forKey: key) ?? []
        var ids: [String] = []
        let group = DispatchGroup()
        for row in rows {
          guard let millis = row["time"] as? NSNumber, let id = row["id"] as? String,
                let title = row["title"] as? String, let body = row["body"] as? String else { continue }
          let date = Date(timeIntervalSince1970: millis.doubleValue / 1000)
          guard date > Date() else { continue }
          let identifier = "petal.release." + id
          ids.append(identifier)
          let content = UNMutableNotificationContent()
          content.title = title
          content.body = body
          content.sound = .default
          let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
          let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
          group.enter()
          center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)) { _ in group.leave() }
        }
        center.removePendingNotificationRequests(withIdentifiers: old.filter { !ids.contains($0) })
        store.set(ids, forKey: key)
        group.notify(queue: .main) { result(nil) }
      }
    FlutterMethodChannel(name: "petal/network", binaryMessenger: messenger).setMethodCallHandler { call, result in
      guard call.method == "wifi" else { result(FlutterMethodNotImplemented); return }
      let monitor = NWPathMonitor()
      monitor.pathUpdateHandler = { path in
        monitor.cancel()
        DispatchQueue.main.async { result(path.status == .satisfied && path.usesInterfaceType(.wifi) && !path.isExpensive) }
      }
      monitor.start(queue: DispatchQueue(label: "petal.network"))
    }
    FlutterMethodChannel(name: "petal/storage", binaryMessenger: messenger).setMethodCallHandler { call, result in
      guard call.method == "freeBytes" else { result(FlutterMethodNotImplemented); return }
      let args = call.arguments as? [String: Any]
      let path = args?["path"] as? String ?? NSHomeDirectory()
      do {
        let attributes = try FileManager.default.attributesOfFileSystem(forPath: path)
        result((attributes[.systemFreeSize] as? NSNumber)?.int64Value)
      } catch { result(FlutterError(code: "storage", message: error.localizedDescription, details: nil)) }
    }
  }
}

private final class PartyNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
  var onInvite: (() -> Void)?

  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    completionHandler(notification.request.content.userInfo["petal_kind"] == nil ? [] : [.banner, .sound])
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void) {
    if response.notification.request.content.userInfo["petal_kind"] as? String == "invite" {
      UserDefaults.standard.set(true, forKey: "petal.openInvite")
      DispatchQueue.main.async { self.onInvite?() }
    }
    completionHandler()
  }
}
