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
                  XCTAssertEqual(animationView.currentRenderingEngine, .coreAnimation)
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

  func testCoreAnimationDuplicateKeyframeTimestampsScaleAndDiscreteHold() throws {
    let json = """
      {
        "v": "5.7.4",
        "fr": 60,
        "ip": 0,
        "op": 100,
        "w": 100,
        "h": 100,
        "nm": "duplicate-scale-keyframes",
        "assets": [
          {
            "id": "precomp_content",
            "layers": [
              {
                "ddd": 0,
                "ind": 2,
                "ty": 4,
                "nm": "Square",
                "sr": 1,
                "ks": {
                  "a": { "a": 0, "k": [0, 0] },
                  "o": { "a": 0, "k": 100 },
                  "p": { "a": 0, "k": [50, 50] },
                  "r": { "a": 0, "k": 0 },
                  "s": { "a": 0, "k": [100, 100] }
                },
                "ao": 0,
                "ip": 0,
                "op": 100,
                "st": 0,
                "bm": 0,
                "shapes": [
                  {
                    "ty": "gr",
                    "it": [
                      {
                        "ty": "rc",
                        "p": { "a": 0, "k": [0, 0] },
                        "r": { "a": 0, "k": 0 },
                        "s": { "a": 0, "k": [60, 60] }
                      },
                      {
                        "ty": "fl",
                        "c": { "a": 0, "k": [1, 0, 0] },
                        "r": 1,
                        "o": { "a": 0, "k": 100 }
                      },
                      {
                        "ty": "tr",
                        "a": { "a": 0, "k": [0, 0] },
                        "o": { "a": 0, "k": 100 },
                        "p": { "a": 0, "k": [0, 0] },
                        "r": { "a": 0, "k": 0 },
                        "s": { "a": 0, "k": [100, 100] }
                      }
                    ]
                  }
                ]
              }
            ]
          }
        ],
        "layers": [
          {
            "ddd": 0,
            "ind": 1,
            "ty": 0,
            "nm": "PreComp",
            "refId": "precomp_content",
            "w": 100,
            "h": 100,
            "sr": 1,
            "ks": {
              "a": { "a": 0, "k": [50, 50] },
              "o": { "a": 0, "k": 100 },
              "p": { "a": 0, "k": [50, 50] },
              "r": { "a": 0, "k": 0 },
              "s": {
                "a": 1,
                "k": [
                  { "t": 0, "s": [100, 100], "h": 1 },
                  { "t": 0, "s": [0, 0], "i": { "x": 1, "y": 1 }, "o": { "x": 0, "y": 0 } },
                  { "t": 0, "s": [0, 0], "h": 1 },
                  { "t": 20, "s": [0, 0], "i": { "x": 1, "y": 1 }, "o": { "x": 0, "y": 0 } },
                  { "t": 60, "s": [100, 100], "h": 1 }
                ]
              }
            },
            "ao": 0,
            "ip": 0,
            "op": 100,
            "st": 0,
            "bm": 0
          }
        ]
      }
      """

    let animation = try JSONDecoder().decode(LottieAnimation.self, from: Data(json.utf8))
    let size = CGSize(width: 100, height: 100)
    let (mainWindow, mainView) = makeRenderedAnimationView(animation: animation, engine: .mainThread, size: size)
    let (caWindow, caView) = makeRenderedAnimationView(animation: animation, engine: .coreAnimation, size: size)
    defer {
      mainWindow.isHidden = true
      caWindow.isHidden = true
    }

    assertValidKeyframeAnimations(in: caView.layer)

    let frames: [(frame: AnimationFrameTime, expectEmpty: Bool)] = [
      (0, true),
      (10, true),
      (40, false),
      (60, false),
      (80, false),
      (100, false),
    ]

    for (frame, expectEmpty) in frames {
      let progress = animation.progressTime(forFrame: frame)
      let mainPixels = renderPixels(of: mainView, progress: progress, size: size)
      let caPixels = renderPixels(of: caView, progress: progress, size: size)
      let mainNonZero = nonZeroPixelCount(mainPixels)
      let caNonZero = nonZeroPixelCount(caPixels)
      if expectEmpty {
        XCTAssertEqual(mainNonZero, 0, "Expected mainThread empty at frame \(frame)")
        XCTAssertEqual(caNonZero, 0, "Expected coreAnimation empty at frame \(frame)")
      } else {
        XCTAssertGreaterThan(mainNonZero, 0, "Expected mainThread visible at frame \(frame)")
        XCTAssertGreaterThan(caNonZero, 0, "Expected coreAnimation visible at frame \(frame)")
      }
      XCTAssertLessThanOrEqual(
        pixelDiffPercentage(mainPixels, caPixels),
        0.5,
        "Rendered mismatch at frame \(frame)"
      )
    }
  }

  func testCoreAnimationDuplicateKeyframeTimestampsOpacityHold() throws {
    let json = """
      {
        "v": "5.7.4",
        "fr": 60,
        "ip": 0,
        "op": 100,
        "w": 100,
        "h": 100,
        "nm": "duplicate-opacity-keyframes",
        "layers": [
          {
            "ddd": 0,
            "ind": 1,
            "ty": 4,
            "nm": "Square",
            "sr": 1,
            "ks": {
              "a": { "a": 0, "k": [0, 0] },
              "o": {
                "a": 1,
                "k": [
                  { "t": 0, "s": [100], "h": 1 },
                  { "t": 0, "s": [0], "i": { "x": 1, "y": 1 }, "o": { "x": 0, "y": 0 } },
                  { "t": 0, "s": [0], "h": 1 },
                  { "t": 40, "s": [0], "i": { "x": 1, "y": 1 }, "o": { "x": 0, "y": 0 } },
                  { "t": 60, "s": [100], "h": 1 }
                ]
              },
              "p": { "a": 0, "k": [50, 50] },
              "r": { "a": 0, "k": 0 },
              "s": { "a": 0, "k": [100, 100] }
            },
            "ao": 0,
            "ip": 0,
            "op": 100,
            "st": 0,
            "bm": 0,
            "shapes": [
              {
                "ty": "gr",
                "it": [
                  {
                    "ty": "rc",
                    "p": { "a": 0, "k": [0, 0] },
                    "r": { "a": 0, "k": 0 },
                    "s": { "a": 0, "k": [60, 60] }
                  },
                  {
                    "ty": "fl",
                    "c": { "a": 0, "k": [1, 0, 0] },
                    "r": 1,
                    "o": { "a": 0, "k": 100 }
                  },
                  {
                    "ty": "tr",
                    "a": { "a": 0, "k": [0, 0] },
                    "o": { "a": 0, "k": 100 },
                    "p": { "a": 0, "k": [0, 0] },
                    "r": { "a": 0, "k": 0 },
                    "s": { "a": 0, "k": [100, 100] }
                  }
                ]
              }
            ]
          }
        ]
      }
      """

    let animation = try JSONDecoder().decode(LottieAnimation.self, from: Data(json.utf8))
    let size = CGSize(width: 100, height: 100)
    let (mainWindow, mainView) = makeRenderedAnimationView(animation: animation, engine: .mainThread, size: size)
    let (caWindow, caView) = makeRenderedAnimationView(animation: animation, engine: .coreAnimation, size: size)
    defer {
      mainWindow.isHidden = true
      caWindow.isHidden = true
    }

    assertValidKeyframeAnimations(in: caView.layer)

    let frames: [(frame: AnimationFrameTime, expectEmpty: Bool)] = [
      (0, true),
      (20, true),
      (50, false),
      (60, false),
      (100, false),
    ]

    for (frame, expectEmpty) in frames {
      let progress = animation.progressTime(forFrame: frame)
      let mainPixels = renderPixels(of: mainView, progress: progress, size: size)
      let caPixels = renderPixels(of: caView, progress: progress, size: size)
      if expectEmpty {
        XCTAssertEqual(nonZeroPixelCount(mainPixels), 0, "Expected mainThread empty at frame \(frame)")
        XCTAssertEqual(nonZeroPixelCount(caPixels), 0, "Expected coreAnimation empty at frame \(frame)")
      } else {
        XCTAssertGreaterThan(nonZeroPixelCount(mainPixels), 0, "Expected mainThread visible at frame \(frame)")
        XCTAssertGreaterThan(nonZeroPixelCount(caPixels), 0, "Expected coreAnimation visible at frame \(frame)")
      }
      XCTAssertLessThanOrEqual(
        pixelDiffPercentage(mainPixels, caPixels),
        0.5,
        "Rendered mismatch at frame \(frame)"
      )
    }
  }

  func testCoreAnimationSingleValueDiscreteHoldMatchesMainThread() throws {
    let cases: [(name: String, keyframesJSON: String, checks: [(progress: AnimationProgressTime, expectEmpty: Bool)])] = [
      (
        name: "leading-hold",
        keyframesJSON: """
          [
            { "s": 0, "t": 0, "h": 1 },
            { "s": 100, "t": 50, "h": 0 },
            { "s": 0, "t": 100, "h": 0 }
          ]
          """,
        checks: [(0.0, true), (0.25, true), (0.5, false), (0.75, false), (1.0, true)]
      ),
      (
        name: "interior-hold",
        keyframesJSON: """
          [
            { "s": 100, "t": 0, "h": 0 },
            { "s": 0, "t": 33, "h": 1 },
            { "s": 0, "t": 66, "h": 0 },
            { "s": 100, "t": 100, "h": 0 }
          ]
          """,
        checks: [(0.0, false), (0.25, false), (0.5, true), (0.75, false), (1.0, false)]
      ),
    ]

    let size = CGSize(width: 100, height: 100)
    for testCase in cases {
      let json = """
        {
          "v": "5.7.6",
          "fr": 30,
          "ip": 0,
          "op": 100,
          "w": 100,
          "h": 100,
          "nm": "\(testCase.name)",
          "layers": [
            {
              "ddd": 0,
              "ind": 1,
              "ty": 4,
              "nm": "Shape Layer 1",
              "sr": 1,
              "ks": {
                "o": { "a": 0, "k": 100 },
                "r": { "a": 0, "k": 0 },
                "p": { "a": 0, "k": [50, 50, 0] },
                "a": { "a": 0, "k": [0, 0, 0] },
                "s": { "a": 0, "k": [100, 100, 100] }
              },
              "ao": 0,
              "shapes": [
                {
                  "ty": "gr",
                  "it": [
                    {
                      "ty": "rc",
                      "p": { "a": 0, "k": [0, 0] },
                      "s": { "a": 0, "k": [60, 60] },
                      "r": { "a": 0, "k": 0 }
                    },
                    {
                      "ty": "fl",
                      "c": { "a": 0, "k": [0.98, 0.74, 0.02, 1] },
                      "o": { "a": 1, "k": \(testCase.keyframesJSON) },
                      "r": 1
                    },
                    {
                      "ty": "tr",
                      "p": { "a": 0, "k": [0, 0] },
                      "a": { "a": 0, "k": [0, 0] },
                      "s": { "a": 0, "k": [100, 100] },
                      "r": { "a": 0, "k": 0 },
                      "o": { "a": 0, "k": 100 }
                    }
                  ]
                }
              ],
              "ip": 0,
              "op": 100,
              "st": 0,
              "bm": 0
            }
          ]
        }
        """

      let animation = try JSONDecoder().decode(LottieAnimation.self, from: Data(json.utf8))
      let (mainWindow, mainView) = makeRenderedAnimationView(animation: animation, engine: .mainThread, size: size)
      let (caWindow, caView) = makeRenderedAnimationView(animation: animation, engine: .coreAnimation, size: size)
      defer {
        mainWindow.isHidden = true
        caWindow.isHidden = true
      }

      assertValidKeyframeAnimations(in: caView.layer)

      for (progress, expectEmpty) in testCase.checks {
        let mainPixels = renderPixels(of: mainView, progress: progress, size: size)
        let caPixels = renderPixels(of: caView, progress: progress, size: size)
        if expectEmpty {
          XCTAssertEqual(nonZeroPixelCount(mainPixels), 0, "\(testCase.name): expected mainThread empty at p=\(progress)")
          XCTAssertEqual(nonZeroPixelCount(caPixels), 0, "\(testCase.name): expected coreAnimation empty at p=\(progress)")
        } else {
          XCTAssertGreaterThan(nonZeroPixelCount(mainPixels), 0, "\(testCase.name): expected mainThread visible at p=\(progress)")
          XCTAssertGreaterThan(
            nonZeroPixelCount(caPixels),
            0,
            "\(testCase.name): expected coreAnimation visible at p=\(progress)"
          )
        }
        XCTAssertEqual(
          pixelDiffPercentage(mainPixels, caPixels),
          0.0,
          "\(testCase.name): rendered mismatch at p=\(progress)"
        )
      }
    }
  }

  // MARK: Private

  private func makeRenderedAnimationView(
    animation: LottieAnimation,
    engine: RenderingEngineOption,
    size: CGSize
  ) -> (UIWindow, LottieAnimationView) {
    let window = UIWindow(frame: CGRect(origin: .zero, size: size))
    window.isHidden = false
    let view = LottieAnimationView(
      animation: animation,
      configuration: .init(renderingEngine: engine)
    )
    view.frame = CGRect(origin: .zero, size: size)
    window.addSubview(view)
    view.layoutIfNeeded()
    view.currentProgress = 0
    view.layer.displayIfNeeded()
    CATransaction.flush()
    return (window, view)
  }

  private func renderPixels(
    of view: LottieAnimationView,
    progress: AnimationProgressTime,
    size: CGSize
  ) -> [UInt8] {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    view.currentProgress = progress
    view.layer.displayIfNeeded()
    CATransaction.commit()
    CATransaction.flush()

    let width = Int(size.width)
    let height = Int(size.height)
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    pixels.withUnsafeMutableBytes { buffer in
      guard
        let baseAddress = buffer.baseAddress,
        let context = CGContext(
          data: baseAddress,
          width: width,
          height: height,
          bitsPerComponent: 8,
          bytesPerRow: width * 4,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
      else { return }
      context.clear(CGRect(origin: .zero, size: size))
      (view.layer.presentation() ?? view.layer).render(in: context)
    }
    return pixels
  }

  private func nonZeroPixelCount(_ pixels: [UInt8]) -> Int {
    var count = 0
    for index in stride(from: 0, to: pixels.count, by: 4) where pixels[index + 3] > 2 {
      count += 1
    }
    return count
  }

  private func pixelDiffPercentage(_ lhs: [UInt8], _ rhs: [UInt8], tolerance: Int = 2) -> Double {
    precondition(lhs.count == rhs.count)
    var diffCount = 0
    for index in stride(from: 0, to: lhs.count, by: 4) {
      let dr = abs(Int(lhs[index]) - Int(rhs[index]))
      let dg = abs(Int(lhs[index + 1]) - Int(rhs[index + 1]))
      let db = abs(Int(lhs[index + 2]) - Int(rhs[index + 2]))
      let da = abs(Int(lhs[index + 3]) - Int(rhs[index + 3]))
      if max(max(dr, dg), max(db, da)) > tolerance {
        diffCount += 1
      }
    }
    let totalPixels = lhs.count / 4
    return Double(diffCount) * 100.0 / Double(totalPixels)
  }

  private func assertValidKeyframeAnimations(in layer: CALayer) {
    func check(_ animation: CAAnimation, key: String) {
      if let group = animation as? CAAnimationGroup {
        for subAnimation in group.animations ?? [] {
          check(subAnimation, key: key)
        }
      } else if let keyframe = animation as? CAKeyframeAnimation {
        XCTAssertGreaterThan(keyframe.duration, 0, "Zero-duration keyframe animation for \(key)")
        if let keyTimes = keyframe.keyTimes {
          for time in keyTimes {
            XCTAssertTrue(time.doubleValue.isFinite, "Non-finite keyTime \(time) for \(key)")
          }
          if keyframe.calculationMode == .discrete, let values = keyframe.values {
            XCTAssertGreaterThanOrEqual(values.count, 2, "Discrete animation for \(key) has < 2 values")
            XCTAssertEqual(keyTimes.count, values.count + 1, "Discrete keyTimes mismatch for \(key)")
          }
        }
      }
    }

    for key in layer.animationKeys() ?? [] {
      if let animation = layer.animation(forKey: key) {
        check(animation, key: key)
      }
    }
    for sublayer in layer.sublayers ?? [] {
      assertValidKeyframeAnimations(in: sublayer)
    }
  }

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
