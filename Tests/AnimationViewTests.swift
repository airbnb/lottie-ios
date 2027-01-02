// Created by Cal Stephens on 11/11/22.
// Copyright © 2022 Airbnb Inc. All rights reserved.

import XCTest

@testable import Lottie

// MARK: - AnimationViewTests

@MainActor
final class AnimationViewTests: XCTestCase {

  // MARK: Internal

  override func setUp() async throws {
    LottieLogger.shared = .printToConsole
  }

  override func tearDown() {
    LottieLogger.shared = LottieLogger()
  }

  func testLoadJsonFile() {
    let animationView = LottieAnimationView(
      name: "LottieLogo1",
      bundle: .lottie,
      subdirectory: Samples.directoryName
    )

    XCTAssertNotNil(animationView.animation)

    let expectation = XCTestExpectation(description: "animationLoaded is called")
    animationView.animationLoaded = { [weak animationView] view, animation in
      XCTAssert(animation === view.animation)
      XCTAssertEqual(view, animationView)
      XCTAssert(Thread.isMainThread)
      expectation.fulfill()
    }

    wait(for: [expectation], timeout: 0.25)
  }

  func testCancelAnimationWhileCreatingDataTask() async throws {
    let url = try XCTUnwrap(Bundle.lottie.url(
      forResource: "HamburgerArrow",
      withExtension: "json",
      subdirectory: Samples.directoryName
    ))
    let task = Task {
      await LottieAnimation.loadedFrom(url: url, session: CancellingURLSession(), animationCache: nil)
    }

    let animation = await task.value
    XCTAssertTrue(task.isCancelled)
    XCTAssertNil(animation)
  }

  func testCancelDotLottieWhileCreatingDataTask() async throws {
    let url = try XCTUnwrap(Bundle.lottie.url(
      forResource: "DotLottie/animation",
      withExtension: "lottie",
      subdirectory: Samples.directoryName
    ))
    let task = Task {
      try await DotLottieFile.loadedFrom(url: url, session: CancellingURLSession(), dotLottieCache: nil)
    }

    do {
      _ = try await task.value
      XCTFail("Expected the download to be cancelled")
    } catch {
      XCTAssertEqual((error as? URLError)?.code, .cancelled)
    }
  }

  func testLoadingDotLottieFromTemporaryDirectoryPreservesSource() async throws {
    let data = try Bundle.lottie.dotLottieData("DotLottie/animation", subdirectory: Samples.directoryName)
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString)
      .appendingPathExtension("lottie")
    try data.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }

    let file = try await DotLottieFile.loadedFrom(filepath: url.path, dotLottieCache: nil)

    XCTAssertFalse(file.animations.isEmpty)
    XCTAssertEqual(try Data(contentsOf: url), data)
  }

  func testLoadDotLottieFileAsyncWithCompletionClosure() {
    let expectation = XCTestExpectation(description: "completion closure is called")

    _ = LottieAnimationView(
      dotLottieName: "DotLottie/animation",
      bundle: .lottie,
      subdirectory: Samples.directoryName,
      completion: { animationView, error in
        XCTAssertNil(error)
        XCTAssertNotNil(animationView.animation)
        XCTAssert(Thread.isMainThread)
        expectation.fulfill()
      }
    )

    XCTExpectFailure("This test case has been flaky in CI", strict: false) {
      wait(for: [expectation], timeout: 1.0)
    }
  }

  func testLoadDotLottieFileAsyncWithDidLoadClosure() {
    let expectation = XCTestExpectation(description: "animationLoaded closure is called")

    let animationView = LottieAnimationView(
      dotLottieName: "DotLottie/animation",
      bundle: .lottie,
      subdirectory: Samples.directoryName
    )

    animationView.animationLoaded = { [weak animationView] view, animation in
      XCTAssert(view.animation === animation)
      XCTAssertEqual(view, animationView)
      XCTAssert(Thread.isMainThread)
      expectation.fulfill()
    }

    wait(for: [expectation], timeout: 1.0)
  }

  func testPlayFromFrameToFrame() {
    XCTExpectFailure("Realtime animation playback tests are flaky in CI", strict: false) {
      let tests: [(fromFrame: AnimationFrameTime?, toFrame: AnimationFrameTime)] = [
        (fromFrame: nil, toFrame: 10),
        (fromFrame: 8, toFrame: 14),
        (fromFrame: 14, toFrame: 0),
      ]

      let engineOptions: [(label: String, engine: RenderingEngineOption)] = [
        ("mainThread", .mainThread),
        ("coreAnimation", .coreAnimation),
        ("automatic", .automatic),
      ]

      let animationSupportedByCoreAnimationRenderingEngine = LottieAnimation.named(
        "Issues/issue_1877",
        bundle: .lottie,
        subdirectory: Samples.directoryName
      )

      let animationUnsupportedByCoreAnimationRenderingEngine = LottieAnimation.named(
        "TypeFace/G",
        bundle: .lottie,
        subdirectory: Samples.directoryName
      )

      let animations = [
        animationSupportedByCoreAnimationRenderingEngine,
        animationUnsupportedByCoreAnimationRenderingEngine,
      ]

      for animation in animations {
        XCTAssertNotNil(animation)
        let window = UIWindow()

        for (test, values) in tests.enumerated() {
          for engine in engineOptions {
            let animationView = LottieAnimationView(
              animation: animation,
              configuration: .init(renderingEngine: engine.engine)
            )

            window.addSubview(animationView)
            defer {
              animationView.removeFromSuperview()
            }

            let animationPlayingExpectation = XCTestExpectation(
              description: "Animation playing case \(test) on engine: \(engine.label)"
            )

            let animationCompleteExpectation = XCTestExpectation(
              description: "Finished playing case \(test) on engine: \(engine.label)"
            )

            // Fulfilled once both of the closures below have run, even if that is after this case has timed out
            let closuresCalledExpectation = XCTestExpectation(
              description: "Called both closures of case \(test) on engine: \(engine.label)"
            )
            closuresCalledExpectation.expectedFulfillmentCount = 2

            animationView.play(fromFrame: values.fromFrame, toFrame: values.toFrame, loopMode: .playOnce) { finished in
              XCTAssertTrue(
                finished,
                "Failed case \(test) on engine: \(engine.label)"
              )

              XCTAssertEqual(
                animationView.currentFrame,
                values.toFrame,
                accuracy: 0.01,
                "Failed case \(test) on engine: \(engine.label)"
              )

              XCTAssertFalse(
                animationView.isAnimationPlaying,
                "Failed case \(test) on engine: \(engine.label)"
              )

              animationCompleteExpectation.fulfill()
              closuresCalledExpectation.fulfill()
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
              animationPlayingExpectation.fulfill()

              // Verify that we're testing at least one case where .automatic falls back to the main thread engine
              if engine.engine == .automatic {
                if animation === animationUnsupportedByCoreAnimationRenderingEngine {
                  XCTAssertEqual(animationView.currentRenderingEngine, .mainThread)
                } else {
                  XCTAssertEqual(animationView.currentRenderingEngine, .coreAnimation(.main))
                }
              }

              XCTAssertTrue(
                animationView.isAnimationPlaying,
                "Failed case \(test) on engine: \(engine.label)"
              )

              // Check that the animation is playing in the correct direction:
              // After a brief delay we should be closer to the from frame than the to frame
              let distanceFromStartFrame = abs((values.fromFrame ?? 0) - animationView.realtimeAnimationFrame)
              let distanceFromEndFrame = abs(values.toFrame - animationView.realtimeAnimationFrame)
              XCTAssertTrue(
                distanceFromStartFrame < distanceFromEndFrame,
                "Failed case \(test) on engine: \(engine.label)"
              )

              closuresCalledExpectation.fulfill()
            }

            wait(for: [animationPlayingExpectation, animationCompleteExpectation], timeout: 1.0)

            // If this case timed out, stop the animation and wait for its closures here.
            // Otherwise they could run after this test has ended, and their failures would be reported in the next test.
            animationView.stop()
            wait(for: [closuresCalledExpectation], timeout: 5.0)
          }
        }
      }
    }
  }

  func testDynamicDisabledMotionRendersStaticFrame() throws {
    let animation = try animationWithReducedMotionMarker(frameTime: 30, durationFrameTime: 30)
    let animationView = LottieAnimationView(
      animation: animation,
      configuration: .init(renderingEngine: .mainThread, reducedMotionOption: .dynamic(returning: .disabledMotion))
    )

    var completed: Bool?
    animationView.play { completed = $0 }

    // The animation should be paused on the first frame of the "reduced motion" marker
    XCTAssertEqual(completed, true)
    XCTAssertFalse(animationView.isAnimationPlaying)
    XCTAssertEqual(animationView.currentFrame, 30)
  }

  func testDynamicReducedMotionPlaysReducedMotionMarker() throws {
    let animation = try animationWithReducedMotionMarker(frameTime: 30, durationFrameTime: 30)
    let animationView = LottieAnimationView(
      animation: animation,
      configuration: .init(renderingEngine: .mainThread, reducedMotionOption: .dynamic(returning: .reducedMotion))
    )

    animationView.play()

    XCTAssertTrue(animationView.isAnimationPlaying)
    XCTAssertEqual(animationView.lottieAnimationLayer.animationContext?.playFrom, 30)
    XCTAssertEqual(animationView.lottieAnimationLayer.animationContext?.playTo, 60)
  }

  func testReducedMotionWithoutMarkerPlaysFullAnimation() throws {
    let animation = try XCTUnwrap(Samples.animation(named: "LottieLogo1"))
    let animationView = LottieAnimationView(
      animation: animation,
      configuration: .init(renderingEngine: .mainThread, reducedMotionOption: .reducedMotion)
    )

    animationView.play()

    XCTAssertTrue(animationView.isAnimationPlaying)
    XCTAssertEqual(animationView.lottieAnimationLayer.animationContext?.playFrom, animation.startFrame)
    XCTAssertEqual(animationView.lottieAnimationLayer.animationContext?.playTo, animation.endFrame)
  }

  func testPlayMarkersCallsCompletionWhenTrailingMarkerIsMissing() throws {
    let animation = try animationWithMarkers([["cm": "first", "tm": 0, "dr": 3]])
    let animationView = LottieAnimationView(
      animation: animation,
      configuration: .init(renderingEngine: .mainThread, reducedMotionOption: .standardMotion)
    )

    let window = UIWindow()
    window.addSubview(animationView)
    defer { animationView.removeFromSuperview() }

    let completionExpectation = XCTestExpectation(description: "Marker sequence completed")
    animationView.play(markers: ["first", "missing"]) { completed in
      XCTAssertTrue(completed)
      XCTAssertEqual(animationView.currentFrame, 3, accuracy: 0.01)
      completionExpectation.fulfill()
    }

    wait(for: [completionExpectation], timeout: 2.0)
    XCTAssertFalse(animationView.isAnimationPlaying)
  }

  func testPlayMarkersSkipsMissingMarkerBetweenMarkers() throws {
    let animation = try animationWithMarkers([
      ["cm": "first", "tm": 0, "dr": 3],
      ["cm": "second", "tm": 10, "dr": 3],
    ])
    let animationView = LottieAnimationView(
      animation: animation,
      configuration: .init(renderingEngine: .mainThread, reducedMotionOption: .standardMotion)
    )

    let window = UIWindow()
    window.addSubview(animationView)
    defer { animationView.removeFromSuperview() }

    let completionExpectation = XCTestExpectation(description: "Marker sequence completed")
    animationView.play(markers: ["first", "missing", "second", "also missing"]) { completed in
      XCTAssertTrue(completed)
      XCTAssertEqual(animationView.currentFrame, 13, accuracy: 0.01)
      completionExpectation.fulfill()
    }

    wait(for: [completionExpectation], timeout: 2.0)
  }

  func testStopResetsToStartFrame() throws {
    // This animation starts at frame 57 rather than frame 0
    let animation = try XCTUnwrap(Samples.animation(named: "Issues/issue_1711"))
    XCTAssertEqual(animation.startFrame, 57)

    for engine in [RenderingEngineOption.mainThread, .coreAnimation] {
      let animationView = LottieAnimationView(
        animation: animation,
        configuration: .init(renderingEngine: engine)
      )

      animationView.currentFrame = 80
      animationView.stop()

      XCTAssertEqual(animationView.currentFrame, animation.startFrame, "\(engine)")
      XCTAssertEqual(animationView.currentTime, 0, "\(engine)")
      XCTAssertEqual(animationView.currentProgress, 0, "\(engine)")
    }
  }

  // MARK: Private

  /// Loads the `LottieLogo1` sample animation with an added "reduced motion" marker
  private func animationWithReducedMotionMarker(
    frameTime: AnimationFrameTime,
    durationFrameTime: AnimationFrameTime
  ) throws -> LottieAnimation {
    try animationWithMarkers([["cm": "reduced motion", "tm": frameTime, "dr": durationFrameTime]])
  }

  /// Loads the `LottieLogo1` sample animation with its markers replaced by the given marker JSON
  private func animationWithMarkers(_ markers: [[String: Any]]) throws -> LottieAnimation {
    let url = try XCTUnwrap(Bundle.lottie.url(
      forResource: "LottieLogo1",
      withExtension: "json",
      subdirectory: Samples.directoryName
    ))

    var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    json["markers"] = markers
    return try LottieAnimation.from(data: JSONSerialization.data(withJSONObject: json))
  }

}

// MARK: - CancellingURLSession

private struct CancellingURLSession: LottieURLSession {
  func lottieDataTask(
    with url: URL,
    completionHandler: @escaping @Sendable (Data?, URLResponse?, (any Error)?) -> Void
  ) -> URLSessionDataTask? {
    let task = URLSession.shared.dataTask(with: url, completionHandler: completionHandler)
    // Cancel synchronously before the loader has a reference to the data task.
    withUnsafeCurrentTask { $0?.cancel() }
    return task
  }
}

// MARK: - HardcodedReducedMotionOptionProvider

/// A `ReducedMotionOptionProvider` that always returns a specific hardcoded mode
private struct HardcodedReducedMotionOptionProvider: ReducedMotionOptionProvider {
  let currentReducedMotionMode: ReducedMotionMode
}

extension ReducedMotionOption {
  /// A `.dynamic` option whose provider always returns the given mode
  fileprivate static func dynamic(returning mode: ReducedMotionMode) -> ReducedMotionOption {
    .dynamic(HardcodedReducedMotionOptionProvider(currentReducedMotionMode: mode), dataID: mode)
  }
}
