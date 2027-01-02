// Created by Cal Stephens on 9/12/23.
// Copyright © 2023 Airbnb Inc. All rights reserved.

import CoreText
import SnapshotTesting
import UIKit
import XCTest

@testable import Lottie

// MARK: - TextProviderTests

@MainActor
final class TextProviderTests: XCTestCase {

  // MARK: Internal

  func testMainThreadTextProvider() async {
    await snapshotTextProviderCalls(
      animationName: "Issues/issue_1949_full_paths",
      configuration: LottieConfiguration(renderingEngine: .mainThread),
      textProvider: LoggingAnimationKeypathTextProvider()
    )
  }

  func testMainThreadLegacyTextProvider() async {
    await snapshotTextProviderCalls(
      animationName: "Issues/issue_1949_full_paths",
      configuration: LottieConfiguration(renderingEngine: .mainThread),
      textProvider: LoggingLegacyAnimationTextProvider()
    )
  }

  func testCoreAnimationTextProvider() async {
    await snapshotTextProviderCalls(
      animationName: "Issues/issue_1949_full_paths",
      configuration: LottieConfiguration(renderingEngine: .coreAnimation),
      textProvider: LoggingAnimationKeypathTextProvider()
    )
  }

  func testCoreAnimationLegacyTextProvider() async {
    await snapshotTextProviderCalls(
      animationName: "Issues/issue_1949_full_paths",
      configuration: LottieConfiguration(renderingEngine: .coreAnimation),
      textProvider: LoggingLegacyAnimationTextProvider()
    )
  }

  func testMainThreadDynamicTextProviderUpdatesWhileIdleAndPlaying() async {
    await assertDynamicTextProviderUpdates(renderingEngine: .mainThread)
  }

  func testCoreAnimationDynamicTextProviderUpdatesWhileIdleAndPlaying() async {
    await assertDynamicTextProviderUpdates(renderingEngine: .coreAnimation)
  }

  func testMainThreadDynamicFontProviderUpdatesWhilePaused() async {
    await assertDynamicFontProviderUpdates(renderingEngine: .mainThread)
  }

  func testCoreAnimationDynamicFontProviderUpdatesWhilePaused() async {
    await assertDynamicFontProviderUpdates(renderingEngine: .coreAnimation)
  }

  // MARK: Private

  private func assertDynamicTextProviderUpdates(
    renderingEngine: RenderingEngineOption,
    line: UInt = #line
  ) async {
    let initialProvider = OverrideTextProvider(overrideText: "time: 0")
    let animationView = await SnapshotConfiguration.makeAnimationView(
      for: "Nonanimating/verifyLineHeight",
      configuration: LottieConfiguration(renderingEngine: renderingEngine),
      customSnapshotConfiguration: .customTextProvider(initialProvider)
    )!

    animationView.flushDisplayForUnitTests()
    XCTAssertEqual(animationView.renderedTextStrings, ["time: 0", "time: 0"], line: line)

    let idleProvider = OverrideTextProvider(overrideText: "time: idle")
    animationView.textProvider = idleProvider
    animationView.flushDisplayForUnitTests()
    XCTAssertEqual(animationView.renderedTextStrings, ["time: idle", "time: idle"], line: line)
    XCTAssertEqual(idleProvider.callCount, 2, line: line)

    animationView.play(fromProgress: 0, toProgress: 1, loopMode: .playOnce)
    animationView.flushDisplayForUnitTests()
    XCTAssertTrue(animationView.isAnimationPlaying, line: line)

    let playingProvider = OverrideTextProvider(overrideText: "time: playing")
    animationView.textProvider = playingProvider
    animationView.flushDisplayForUnitTests()
    XCTAssertEqual(animationView.renderedTextStrings, ["time: playing", "time: playing"], line: line)
    XCTAssertEqual(playingProvider.callCount, 2, line: line)
    XCTAssertTrue(animationView.isAnimationPlaying, line: line)

    animationView.stop()
    animationView.flushDisplayForUnitTests()
    XCTAssertFalse(animationView.isAnimationPlaying, line: line)
    XCTAssertEqual(animationView.currentFrame, 0, accuracy: 0.001, line: line)

    for step in 1...3 {
      let expected = "time: after_stop_\(step)"
      let provider = OverrideTextProvider(overrideText: expected)
      animationView.textProvider = provider
      animationView.flushDisplayForUnitTests()
      XCTAssertEqual(animationView.renderedTextStrings, [expected, expected], line: line)
      XCTAssertEqual(provider.callCount, 2, line: line)
    }

    animationView.currentFrame = 5
    animationView.flushDisplayForUnitTests()

    let pausedProvider = OverrideTextProvider(overrideText: "time: paused_5")
    animationView.textProvider = pausedProvider
    animationView.flushDisplayForUnitTests()
    XCTAssertEqual(animationView.renderedTextStrings, ["time: paused_5", "time: paused_5"], line: line)
    XCTAssertEqual(pausedProvider.callCount, 2, line: line)
  }

  private func assertDynamicFontProviderUpdates(
    renderingEngine: RenderingEngineOption,
    line: UInt = #line
  ) async {
    let animationView = await SnapshotConfiguration.makeAnimationView(
      for: "Nonanimating/verifyLineHeight",
      configuration: LottieConfiguration(renderingEngine: renderingEngine),
      customSnapshotConfiguration: .customTextProvider(OverrideTextProvider(overrideText: "time: font"))
    )!

    animationView.flushDisplayForUnitTests()

    animationView.currentFrame = 5
    animationView.flushDisplayForUnitTests()

    let courierProvider = OverrideFontProvider(fontName: "Courier-Bold")
    animationView.fontProvider = courierProvider
    animationView.flushDisplayForUnitTests()
    XCTAssertEqual(animationView.renderedFontNames, ["Courier-Bold", "Courier-Bold"], line: line)
    XCTAssertEqual(courierProvider.callCount, 2, line: line)

    animationView.currentFrame = 0
    animationView.flushDisplayForUnitTests()

    let timesProvider = OverrideFontProvider(fontName: "TimesNewRomanPS-BoldMT")
    animationView.fontProvider = timesProvider
    animationView.flushDisplayForUnitTests()
    XCTAssertEqual(animationView.renderedFontNames, ["TimesNewRomanPS-BoldMT", "TimesNewRomanPS-BoldMT"], line: line)
    XCTAssertEqual(timesProvider.callCount, 2, line: line)
  }

  private func snapshotTextProviderCalls(
    animationName: String,
    configuration: LottieConfiguration,
    textProvider: LoggingTextProvider,
    function: String = #function,
    line: UInt = #line
  ) async {
    let textProviderCalls = await textProviderCalls(
      animationName: animationName,
      configuration: configuration,
      textProvider: textProvider
    )

    assertSnapshot(
      matching: textProviderCalls.sorted().joined(separator: "\n"),
      as: .description,
      named: animationName,
      testName: function,
      line: line
    )
  }

  private func textProviderCalls(
    animationName: String,
    configuration: LottieConfiguration,
    textProvider: LoggingTextProvider
  ) async -> [String] {
    let animationView = await SnapshotConfiguration.makeAnimationView(
      for: animationName,
      configuration: configuration,
      customSnapshotConfiguration: .customTextProvider(textProvider)
    )!

    animationView.renderContentsForUnitTests()

    return textProvider.methodCalls
  }
}

// MARK: - LoggingTextProvider

protocol LoggingTextProvider: AnimationKeypathTextProvider {
  var methodCalls: [String] { get }
}

// MARK: - LoggingLegacyAnimationTextProvider

/// A `LegacyAnimationTextProvider` that logs all of the calls to its `textFor` method
private final class LoggingLegacyAnimationTextProvider: LegacyAnimationTextProvider, LoggingTextProvider {

  // MARK: Lifecycle

  init() { }

  // MARK: Internal

  var methodCalls = [String]()

  func textFor(keypathName: String, sourceText: String) -> String {
    methodCalls.append("textFor(keypathName: \"\(keypathName)\", sourceText: \"\(sourceText)\")")
    return sourceText
  }

}

// MARK: - LoggingAnimationKeypathTextProvider

/// A `LegacyAnimationTextProvider` that logs all of the calls to its `textFor` method
private final class LoggingAnimationKeypathTextProvider: AnimationKeypathTextProvider, LoggingTextProvider {

  // MARK: Lifecycle

  init() { }

  // MARK: Internal

  var methodCalls = [String]()

  func text(for keypath: AnimationKeypath, sourceText: String) -> String? {
    let keypathString = keypath.keys.joined(separator: ".")
    methodCalls.append("text(for: \"\(keypathString)\", sourceText: \"\(sourceText)\")")
    return nil
  }
}

// MARK: - OverrideTextProvider

private final class OverrideTextProvider: AnimationKeypathTextProvider, Equatable {

  // MARK: Lifecycle

  init(overrideText: String) {
    self.overrideText = overrideText
  }

  // MARK: Internal

  let overrideText: String
  var callCount = 0

  static func ==(_ lhs: OverrideTextProvider, _ rhs: OverrideTextProvider) -> Bool {
    lhs.overrideText == rhs.overrideText
  }

  func text(for _: AnimationKeypath, sourceText _: String) -> String? {
    callCount += 1
    return overrideText
  }

}

// MARK: - OverrideFontProvider

private final class OverrideFontProvider: AnimationFontProvider, Equatable {

  // MARK: Lifecycle

  init(fontName: String) {
    self.fontName = fontName
  }

  // MARK: Internal

  let fontName: String
  var callCount = 0

  static func ==(_ lhs: OverrideFontProvider, _ rhs: OverrideFontProvider) -> Bool {
    lhs.fontName == rhs.fontName
  }

  func fontFor(family _: String, size: CGFloat) -> CTFont? {
    callCount += 1
    return CTFontCreateWithName(fontName as CFString, size, nil)
  }

}

extension LottieAnimationView {

  // MARK: Internal

  /// Causes this `LottieAnimationView` to render its contents immediately
  func renderContentsForUnitTests() {
    if let mainThreadAnimationLayer = lottieAnimationLayer.animationLayer as? MainThreadAnimationLayer {
      mainThreadAnimationLayer.forceDisplayUpdate()
    } else if let coreAnimationLayer = lottieAnimationLayer.animationLayer as? CoreAnimationLayer {
      // `forceDisplayUpdate()` is not implemented for `CoreAnimationLayer`, so instead we call
      // `display()` to force it to render any pending animation configurations.
      coreAnimationLayer.display()
    }
  }

  // MARK: Fileprivate

  fileprivate var renderedTextStrings: [String?] {
    textRenderLayers.map(\.text)
  }

  fileprivate var renderedFontNames: [String?] {
    textRenderLayers.map { layer in
      layer.font.map { CTFontCopyPostScriptName($0) as String }
    }
  }

  /// Flushes any pending Core Animation transaction and displays dirty animation layers.
  fileprivate func flushDisplayForUnitTests() {
    CATransaction.flush()
    lottieAnimationLayer.animationLayer?.displayIfNeeded()
    CATransaction.flush()
  }

  // MARK: Private

  private var textRenderLayers: [CoreTextRenderLayer] {
    var result = [CoreTextRenderLayer]()
    func visit(_ layer: CALayer) {
      if let textRenderLayer = layer as? CoreTextRenderLayer {
        result.append(textRenderLayer)
      }
      for sublayer in layer.sublayers ?? [] {
        visit(sublayer)
      }
    }
    visit(lottieAnimationLayer)
    return result
  }
}
