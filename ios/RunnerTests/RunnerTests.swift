import Flutter
import UIKit
import XCTest

class RunnerTests: XCTestCase {
  @MainActor
  func testLaunchMarkAndAppearance() throws {
    let storyboard = UIStoryboard(name: "LaunchScreen", bundle: .main)
    let controller = try XCTUnwrap(storyboard.instantiateInitialViewController())
    let view = try XCTUnwrap(controller.view)
    let mark = try XCTUnwrap(view.subviews.compactMap { $0 as? UIImageView }.first)
    let image = try XCTUnwrap(mark.image)
    XCTAssertEqual(image.size, CGSize(width: 67, height: 84))
    for size in [CGSize(width: 390, height: 844), CGSize(width: 844, height: 390)] {
      view.frame = CGRect(origin: .zero, size: size)
      view.setNeedsLayout()
      view.layoutIfNeeded()
      XCTAssertEqual(mark.center.x, view.bounds.midX, accuracy: 0.5)
      XCTAssertEqual(mark.center.y, view.bounds.midY, accuracy: 0.5)
    }
    let background = try XCTUnwrap(view.backgroundColor)
    let accent = try XCTUnwrap(UIColor(named: "AccentColor"))
    let light = UITraitCollection(userInterfaceStyle: .light)
    let dark = UITraitCollection(userInterfaceStyle: .dark)
    XCTAssertNotEqual(background.resolvedColor(with: light), background.resolvedColor(with: dark))
    XCTAssertNotEqual(accent.resolvedColor(with: light), accent.resolvedColor(with: dark))
  }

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
