//
//  AnimationConfigurationTests.swift
//  LottieTests
//
//  Created by YOUNGSUN on 8/25/25.
//

import XCTest

@testable import Lottie

final class AnimationConfigurationTests: XCTestCase {

  // MARK: Internal

  func testExpectedDuration() {
    let context = AnimationContext(playFrom: 0, playTo: 60, framerate: 30, closure: nil)
    let timing = CoreAnimationLayer.CAMediaTimingConfiguration(autoreverses: false, repeatCount: 1, speed: 1, timeOffset: 0)
    let config = CoreAnimationLayer.AnimationConfiguration(
      animationContext: context,
      timingConfiguration: timing,
      recordHierarchyKeypath: nil
    )

    XCTAssertEqual(config.expectedAnimationDuration, 2.0, accuracy: 0.0001)
  }

  func testExpectedDuration_withAutoreverse() {
    let context = AnimationContext(playFrom: 0, playTo: 60, framerate: 30, closure: nil)
    let timing = CoreAnimationLayer.CAMediaTimingConfiguration(autoreverses: true, repeatCount: 1, speed: 1, timeOffset: 0)
    let config = CoreAnimationLayer.AnimationConfiguration(
      animationContext: context,
      timingConfiguration: timing,
      recordHierarchyKeypath: nil
    )

    XCTAssertEqual(config.expectedAnimationDuration, 4.0, accuracy: 0.0001)
  }

  func testExpectedDuration_withRepeats() {
    let context = AnimationContext(playFrom: 0, playTo: 60, framerate: 30, closure: nil)
    let timing = CoreAnimationLayer.CAMediaTimingConfiguration(autoreverses: false, repeatCount: 3, speed: 1, timeOffset: 0)
    let config = CoreAnimationLayer.AnimationConfiguration(
      animationContext: context,
      timingConfiguration: timing,
      recordHierarchyKeypath: nil
    )

    XCTAssertEqual(config.expectedAnimationDuration, 6.0, accuracy: 0.0001)
  }

  func testExpectedDuration_withSpeed() {
    let context = AnimationContext(playFrom: 0, playTo: 60, framerate: 30, closure: nil)
    let timing = CoreAnimationLayer.CAMediaTimingConfiguration(autoreverses: false, repeatCount: 1, speed: 2, timeOffset: 0)
    let config = CoreAnimationLayer.AnimationConfiguration(
      animationContext: context,
      timingConfiguration: timing,
      recordHierarchyKeypath: nil
    )

    XCTAssertEqual(config.expectedAnimationDuration, 1.0, accuracy: 0.0001)
  }

  func testExpectedDuration_withAutoreverse_withRepeats_withSpeed() {
    let context = AnimationContext(playFrom: 0, playTo: 60, framerate: 30, closure: nil)
    let timing = CoreAnimationLayer.CAMediaTimingConfiguration(autoreverses: true, repeatCount: 3, speed: 2, timeOffset: 0)
    let config = CoreAnimationLayer.AnimationConfiguration(
      animationContext: context,
      timingConfiguration: timing,
      recordHierarchyKeypath: nil
    )

    XCTAssertEqual(config.expectedAnimationDuration, 6.0, accuracy: 0.0001)
  }

  func testExpectedDuration_ComplexContext() {
    let context = AnimationContext(playFrom: 30, playTo: 300, framerate: 30, closure: nil)
    let timing = CoreAnimationLayer.CAMediaTimingConfiguration(autoreverses: true, repeatCount: 3, speed: 2, timeOffset: 2)
    let config = CoreAnimationLayer.AnimationConfiguration(
      animationContext: context,
      timingConfiguration: timing,
      recordHierarchyKeypath: nil
    )

    XCTAssertEqual(config.expectedAnimationDuration, 25.0, accuracy: 0.0001)
  }

  func testExpectedDuration_whenPlayingBackwards() {
    let context = AnimationContext(playFrom: 60, playTo: 0, framerate: 30, closure: nil)
    let timing = CoreAnimationLayer.CAMediaTimingConfiguration(autoreverses: false, repeatCount: 1, speed: 1, timeOffset: 0)
    let config = CoreAnimationLayer.AnimationConfiguration(
      animationContext: context,
      timingConfiguration: timing,
      recordHierarchyKeypath: nil
    )

    XCTAssertEqual(config.expectedAnimationDuration, 2.0, accuracy: 0.0001)
  }

  func testIsAnimationPlaying_whenPlayingBackwardsWithoutPlaceholderAnimation() throws {
    let animation = try makeTestAnimation(startFrame: 0, endFrame: 60, framerate: 30)
    let layer = LottieAnimationLayer(
      animation: animation,
      configuration: .init(renderingEngine: .coreAnimation)
    )

    layer.play(fromFrame: 60, toFrame: 0, loopMode: .playOnce)
    let coreAnimationLayer = try XCTUnwrap(layer.rootAnimationLayer as? CoreAnimationLayer)
    coreAnimationLayer.displayIfNeeded()
    // Simulate Core Animation removing the placeholder animation while still within the duration
    // (e.g. when backgrounded with `backgroundBehavior == .continuePlaying`).
    coreAnimationLayer.removeAnimation(forKey: "animationProgress")

    XCTAssertTrue(layer.isAnimationPlaying)
  }

  func testTimeOffset_whenLoopingBackwardsWithPositiveSpeed() throws {
    let animation = try makeTestAnimation(startFrame: 0, endFrame: 60, framerate: 30)
    let layer = LottieAnimationLayer(
      animation: animation,
      configuration: .init(renderingEngine: .coreAnimation)
    )

    layer.currentFrame = 15
    layer.animationSpeed = 1
    layer.play(fromFrame: 60, toFrame: 0, loopMode: .loop)
    let coreAnimationLayer = try XCTUnwrap(layer.rootAnimationLayer as? CoreAnimationLayer)
    coreAnimationLayer.displayIfNeeded()

    let progressAnimation = try XCTUnwrap(coreAnimationLayer.animation(forKey: "animationProgress"))
    XCTAssertEqual(progressAnimation.timeOffset, 1.5, accuracy: 0.0001)
  }

  func testTimeOffset_whenLoopingBackwardsFromAndToWithNegativeSpeed() throws {
    let animation = try makeTestAnimation(startFrame: 0, endFrame: 60, framerate: 30)
    let layer = LottieAnimationLayer(
      animation: animation,
      configuration: .init(renderingEngine: .coreAnimation)
    )

    layer.currentFrame = 15
    layer.animationSpeed = -1
    layer.play(fromFrame: 60, toFrame: 0, loopMode: .loop)
    let coreAnimationLayer = try XCTUnwrap(layer.rootAnimationLayer as? CoreAnimationLayer)
    coreAnimationLayer.displayIfNeeded()

    let progressAnimation = try XCTUnwrap(coreAnimationLayer.animation(forKey: "animationProgress"))
    XCTAssertEqual(progressAnimation.timeOffset, 0.5, accuracy: 0.0001)
  }

  func testTimeOffset_whenLoopingForwardWithNegativeSpeed() throws {
    let animation = try makeTestAnimation(startFrame: 0, endFrame: 60, framerate: 30)
    let layer = LottieAnimationLayer(
      animation: animation,
      configuration: .init(renderingEngine: .coreAnimation)
    )

    layer.currentFrame = 15
    layer.animationSpeed = -1
    layer.play(fromFrame: 0, toFrame: 60, loopMode: .loop)
    let coreAnimationLayer = try XCTUnwrap(layer.rootAnimationLayer as? CoreAnimationLayer)
    coreAnimationLayer.displayIfNeeded()

    let progressAnimation = try XCTUnwrap(coreAnimationLayer.animation(forKey: "animationProgress"))
    XCTAssertEqual(progressAnimation.timeOffset, 1.5, accuracy: 0.0001)
  }

  // MARK: Private

  private func makeTestAnimation(
    startFrame: Double,
    endFrame: Double,
    framerate: Double
  ) throws -> LottieAnimation {
    let json: [String: Any] = [
      "v": "5.5.7",
      "fr": framerate,
      "ip": startFrame,
      "op": endFrame,
      "w": 100,
      "h": 100,
      "layers": [],
    ]
    return try LottieAnimation.from(data: JSONSerialization.data(withJSONObject: json))
  }

}
