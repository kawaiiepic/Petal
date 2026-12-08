import Flutter
import UIKit
import XCTest

class RunnerTests: XCTestCase {
  @MainActor
  func testColdLaunchDisplaysFlutter() {
    let rendered = NSPredicate { _, _ in
      let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      return scenes.flatMap { $0.windows }.contains { window in
        guard let flutter = window.rootViewController as? FlutterViewController else { return false }
        return flutter.isDisplayingFlutterUI
      }
    }
    let firstFrame = expectation(for: rendered, evaluatedWith: nil)
    wait(for: [firstFrame], timeout: 90)
  }
}
