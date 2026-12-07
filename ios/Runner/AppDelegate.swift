import Flutter
import UIKit
import Network
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    let center = UNUserNotificationCenter.current()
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
          guard let millis = row["time"] as? NSNumber, let body = row["body"] as? String else { continue }
          let date = Date(timeIntervalSince1970: millis.doubleValue / 1000)
          guard date > Date() else { continue }
          let identifier = "petal.release." + millis.stringValue
          ids.append(identifier)
          let content = UNMutableNotificationContent()
          content.title = "Released today"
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
