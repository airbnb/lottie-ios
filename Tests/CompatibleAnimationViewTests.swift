// Created by Cal Stephens on 12/27/22.
// Copyright © 2022 Airbnb Inc. All rights reserved.

import SnapshotTesting
import XCTest

@testable import Lottie

@MainActor
final class CompatibleAnimationViewTests: XCTestCase {

  // MARK: Internal

  func testCompatibleAnimationView() throws {
    XCTAssert(try SnapshotTests.enabled)

    #if os(iOS)
    let animation = CompatibleAnimation(name: "LottieLogo2", subdirectory: Samples.directoryName, bundle: .lottie)
    let animationView = CompatibleAnimationView(compatibleAnimation: animation)
    animationView.frame.size = try XCTUnwrap(animation.animation?.snapshotSize(for: .default))
    animationView.currentProgress = 0.5
    assertSnapshot(matching: animationView, as: .imageOfPresentationLayer())
    #endif
  }

  func testAnimationSize() throws {
    let animationView = CompatibleAnimationView(frame: .zero)
    XCTAssertEqual(animationView.animationSize, .zero)

    let animation = CompatibleAnimation(name: "LottieLogo2", subdirectory: Samples.directoryName, bundle: .lottie)
    animationView.compatibleAnimation = animation
    XCTAssertEqual(animationView.animationSize, try XCTUnwrap(animation.animation?.size))
    XCTAssertNotEqual(animationView.animationSize, .zero)

    animationView.compatibleAnimation = nil
    XCTAssertEqual(animationView.animationSize, .zero)
  }

  func testSetAnimationFromData() throws {
    let data = try sampleAnimationData(named: "LottieLogo1")
    let expectedAnimation = try LottieAnimation.from(data: data)

    let animationView = CompatibleAnimationView(frame: .zero)
    animationView.setAnimation(data: data)
    XCTAssertEqual(animationView.animationSize, expectedAnimation.size)
    XCTAssertEqual(animationView.duration, expectedAnimation.duration)
  }

  func testSetAnimationFromDataReplacesCompatibleAnimation() throws {
    let animation = CompatibleAnimation(name: "LottieLogo2", subdirectory: Samples.directoryName, bundle: .lottie)
    let animationView = CompatibleAnimationView(compatibleAnimation: animation)

    let data = try sampleAnimationData(named: "LottieLogo1")
    animationView.setAnimation(data: data)
    XCTAssertNil(animationView.compatibleAnimation)
    XCTAssertEqual(animationView.duration, try LottieAnimation.from(data: data).duration)
  }

  func testSetAnimationFromInvalidData() throws {
    let animationView = CompatibleAnimationView(frame: .zero)
    try animationView.setAnimation(data: sampleAnimationData(named: "LottieLogo1"))
    XCTAssertNotEqual(animationView.animationSize, .zero)

    animationView.setAnimation(data: Data("not a Lottie animation".utf8))
    XCTAssertEqual(animationView.animationSize, .zero)
    XCTAssertEqual(animationView.duration, 0)
  }

  // MARK: Private

  private func sampleAnimationData(named name: String) throws -> Data {
    let url = try XCTUnwrap(Bundle.lottie.url(
      forResource: name,
      withExtension: "json",
      subdirectory: Samples.directoryName
    ))

    return try Data(contentsOf: url)
  }
}
