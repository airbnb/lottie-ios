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

  func testKeyframeAnimation_whenFinalKeyframeChangesToHold_omitsZeroDurationSegment() throws {
    let keyframes: [[String: Any]] = [
      ["t": 0, "s": [0], "e": [100]],
      ["t": 60, "s": [100], "h": 1],
    ]
    let segments = try opacityKeyframeAnimations(startFrame: 0, endFrame: 60, keyframes: keyframes)

    XCTAssertEqual(segments.count, 1)
    for segment in segments {
      XCTAssertGreaterThan(segment.duration, 0)
      assertValidKeyTimes(segment)
    }
    let first = try XCTUnwrap(segments.first)
    XCTAssertEqual(first.calculationMode, .linear)
    XCTAssertEqual(first.duration, 2.0, accuracy: 0.0001)
  }

  func testKeyframeAnimation_whenFinalKeyframeChangesFromHoldToLinear_omitsZeroDurationSegment() throws {
    let keyframes: [[String: Any]] = [
      ["t": 0, "s": [0], "e": [100], "h": 1],
      ["t": 60, "s": [100]],
    ]
    let segments = try opacityKeyframeAnimations(startFrame: 0, endFrame: 60, keyframes: keyframes)

    XCTAssertEqual(segments.count, 1)
    for segment in segments {
      XCTAssertGreaterThan(segment.duration, 0)
      assertValidKeyTimes(segment)
    }
    let first = try XCTUnwrap(segments.first)
    XCTAssertEqual(first.calculationMode, .discrete)
    XCTAssertEqual(first.duration, 2.0, accuracy: 0.0001)
  }

  func testKeyframeAnimation_whenIsHoldChangesAtDuplicateFrameTime_omitsZeroDurationSegment() throws {
    let keyframes: [[String: Any]] = [
      ["t": 0, "s": [0], "e": [50]],
      ["t": 30, "s": [50], "e": [100], "h": 1],
      ["t": 30, "s": [100], "e": [100]],
      ["t": 60, "s": [100]],
    ]
    let segments = try opacityKeyframeAnimations(startFrame: 0, endFrame: 60, keyframes: keyframes)

    XCTAssertEqual(segments.count, 2)
    for segment in segments {
      XCTAssertGreaterThan(segment.duration, 0)
      assertValidKeyTimes(segment)
    }
    XCTAssertEqual(segments[0].beginTime, 0.0, accuracy: 0.0001)
    XCTAssertEqual(segments[0].duration, 1.0, accuracy: 0.0001)
    XCTAssertEqual(segments[1].beginTime, 1.0, accuracy: 0.0001)
    XCTAssertEqual(segments[1].duration, 1.0, accuracy: 0.0001)
  }

  func testKeyframeAnimation_whenFinalHoldKeyframeIsBeforeEndFrame_preservesTrailingHoldSegment() throws {
    let keyframes: [[String: Any]] = [
      ["t": 0, "s": [0], "e": [50]],
      ["t": 30, "s": [50], "h": 1],
    ]
    let segments = try opacityKeyframeAnimations(startFrame: 0, endFrame: 60, keyframes: keyframes)

    XCTAssertEqual(segments.count, 2)
    for segment in segments {
      XCTAssertGreaterThan(segment.duration, 0)
      assertValidKeyTimes(segment)
    }
    XCTAssertEqual(segments[0].calculationMode, .linear)
    XCTAssertEqual(segments[0].duration, 1.0, accuracy: 0.0001)
    XCTAssertEqual(segments[1].calculationMode, .discrete)
    XCTAssertEqual(segments[1].beginTime, 1.0, accuracy: 0.0001)
    XCTAssertEqual(segments[1].duration, 1.0, accuracy: 0.0001)
  }

  func testKeyframeAnimation_whenAllSegmentsHaveZeroDuration_omitsAnimation() throws {
    let keyframes: [[String: Any]] = [
      ["t": 0, "s": [0], "h": 1],
      ["t": 0, "s": [100]],
    ]
    let solidContentLayer = try makeSolidContentLayer(startFrame: 0, endFrame: 0, opacityKeyframes: keyframes)
    XCTAssertNil(solidContentLayer.animation(forKey: "opacity"))
  }

  // MARK: Private

  private func opacityKeyframeAnimations(
    startFrame: Double,
    endFrame: Double,
    keyframes: [[String: Any]]
  ) throws -> [CAKeyframeAnimation] {
    let solidContentLayer = try makeSolidContentLayer(
      startFrame: startFrame,
      endFrame: endFrame,
      opacityKeyframes: keyframes
    )
    let animation = try XCTUnwrap(solidContentLayer.animation(forKey: "opacity"))
    return collectKeyframeAnimations(in: animation)
  }

  private func makeSolidContentLayer(
    startFrame: Double,
    endFrame: Double,
    opacityKeyframes: [[String: Any]]
  ) throws -> CALayer {
    let json: [String: Any] = [
      "v": "5.5.7",
      "fr": 30,
      "ip": startFrame,
      "op": endFrame,
      "w": 100,
      "h": 100,
      "layers": [
        [
          "ty": 1,
          "ind": 1,
          "nm": "Solid",
          "sw": 100,
          "sh": 100,
          "sc": "#ff0000",
          "ip": startFrame,
          "op": endFrame,
          "st": 0,
          "ks": [
            "a": ["a": 0, "k": [0, 0, 0]],
            "p": ["a": 0, "k": [0, 0, 0]],
            "s": ["a": 0, "k": [100, 100, 100]],
            "r": ["a": 0, "k": 0],
            "o": ["a": 1, "k": opacityKeyframes],
          ],
        ]
      ],
    ]
    let animation = try LottieAnimation.from(data: JSONSerialization.data(withJSONObject: json))
    let layer = LottieAnimationLayer(
      animation: animation,
      configuration: .init(renderingEngine: .coreAnimation)
    )
    let coreAnimationLayer = try XCTUnwrap(layer.rootAnimationLayer as? CoreAnimationLayer)
    coreAnimationLayer.playAnimation(configuration: .init(
      animationContext: .init(playFrom: startFrame, playTo: endFrame, framerate: 30, closure: nil),
      timingConfiguration: .init(autoreverses: false, repeatCount: 1, speed: 1, timeOffset: 0)
    ))
    coreAnimationLayer.displayIfNeeded()

    return try XCTUnwrap(coreAnimationLayer.allSublayers.first(where: { $0.name == "Solid (Content)" }))
  }

  private func collectKeyframeAnimations(in animation: CAAnimation) -> [CAKeyframeAnimation] {
    if let group = animation as? CAAnimationGroup {
      return (group.animations ?? []).flatMap { collectKeyframeAnimations(in: $0) }
    } else if let keyframeAnimation = animation as? CAKeyframeAnimation {
      return [keyframeAnimation]
    }
    return []
  }

  private func assertValidKeyTimes(
    _ animation: CAKeyframeAnimation,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let keyTimes = animation.keyTimes?.map(\.doubleValue) ?? []
    XCTAssertFalse(keyTimes.isEmpty, "Expected non-empty keyTimes", file: file, line: line)
    for keyTime in keyTimes {
      XCTAssertTrue(keyTime.isFinite, "Expected finite keyTime, got \(keyTime)", file: file, line: line)
    }
    XCTAssertEqual(keyTimes.first, 0.0, file: file, line: line)
    XCTAssertEqual(keyTimes.last, 1.0, file: file, line: line)
  }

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
