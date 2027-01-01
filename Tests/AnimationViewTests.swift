// Created by Cal Stephens on 11/11/22.
// Copyright © 2022 Airbnb Inc. All rights reserved.

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif
import QuartzCore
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

  func testSharedTrackMatteParentResolutionAndRendering() throws {
    // 3 horizontal bands (y=10..30 red, y=40..60 green, y=70..90 blue), all referencing
    // the same matte layer (ind=10, td=1, parent=20). The matte covers x=[0..50] in comp
    // space via its parent offset (+25, 0) + local rect centered at (0, 50) of size 50x100.
    let json = """
      {
        "v": "5.7.0", "fr": 30, "ip": 0, "op": 30, "w": 100, "h": 100, "nm": "shared-tp",
        "assets": [],
        "layers": [
          {
            "ind": 20, "ty": 3, "nm": "matte-parent", "ip": 0, "op": 30, "st": 0,
            "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[25,0,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} }
          },
          {
            "ind": 10, "ty": 4, "nm": "shared-matte", "parent": 20, "td": 1, "ip": 0, "op": 30, "st": 0,
            "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[0,50,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
            "shapes": [
              { "ty": "rc", "d": 1, "s": {"a":0,"k":[50,100]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
              { "ty": "fl", "c": {"a":0,"k":[1,1,1,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
            ]
          },
          {
            "ind": 1, "ty": 4, "nm": "band-red", "tt": 1, "tp": 10, "ip": 0, "op": 30, "st": 0,
            "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[50,20,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
            "shapes": [
              { "ty": "rc", "d": 1, "s": {"a":0,"k":[100,20]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
              { "ty": "fl", "c": {"a":0,"k":[1,0,0,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
            ]
          },
          {
            "ind": 2, "ty": 4, "nm": "band-green", "tt": 1, "tp": 10, "ip": 0, "op": 30, "st": 0,
            "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[50,50,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
            "shapes": [
              { "ty": "rc", "d": 1, "s": {"a":0,"k":[100,20]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
              { "ty": "fl", "c": {"a":0,"k":[0,1,0,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
            ]
          },
          {
            "ind": 3, "ty": 4, "nm": "band-blue", "tt": 1, "tp": 10, "ip": 0, "op": 30, "st": 0,
            "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[50,80,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
            "shapes": [
              { "ty": "rc", "d": 1, "s": {"a":0,"k":[100,20]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
              { "ty": "fl", "c": {"a":0,"k":[0,0,1,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
            ]
          }
        ]
      }
      """

    let animation = try LottieAnimation.from(data: Data(json.utf8))
    let layersInZOrder = Array(animation.layers.reversed())
    let pairing = layersInZOrder.resolveTrackMattes()

    let matteOffset = try XCTUnwrap(layersInZOrder.firstIndex(where: { $0.index == 10 }))
    XCTAssertEqual(pairing.matteSourceOffsets, [matteOffset])
    for index in [1, 2, 3] {
      let layerOffset = try XCTUnwrap(layersInZOrder.firstIndex(where: { $0.index == index }))
      XCTAssertEqual(pairing.matteOffsets[layerOffset], matteOffset)
    }

    #if os(iOS) || os(macOS)
    let mt = renderPixels(animation: animation, engine: .mainThread, progress: 0.5)
    let ca = renderPixels(animation: animation, engine: .coreAnimation, progress: 0.5)

    /// Verify all 3 bands get distinct non-nil mask layers in Main Thread.
    let mtMasks = ["band-red", "band-green", "band-blue"].compactMap { name in
      findLayer(named: name, in: mt.rootLayer)?.mask
    }
    XCTAssertEqual(mtMasks.count, 3)
    XCTAssertEqual(Set(mtMasks.map(ObjectIdentifier.init)).count, 3)

    /// Verify all 3 masked containers exist with distinct masks in Core Animation.
    let caMasks = ["band-red (parent, masked)", "band-green (parent, masked)", "band-blue (parent, masked)"].compactMap { name in
      findLayer(named: name, in: ca.rootLayer)?.mask
    }
    XCTAssertEqual(caMasks.count, 3)
    XCTAssertEqual(Set(caMasks.map(ObjectIdentifier.init)).count, 3)

    // Verify the shared matte source is never rendered as a standalone sublayer.
    XCTAssertNil(findLayer(named: "shared-matte", in: mt.rootLayer, includeMasks: false))
    XCTAssertNil(findLayer(named: "shared-matte", in: ca.rootLayer, includeMasks: false))

    // Verify rendered parity: left half (x=25) shows all 3 bands (red, green, blue); right half (x=75) is masked out.
    for (name, pixels) in [("mainThread", mt.pixels), ("coreAnimation", ca.pixels)] {
      let leftSamples = [20, 50, 80].map { pixelRGBA(pixels, width: 100, x: 25, y: $0) }
      XCTAssertTrue(
        leftSamples.contains(where: { $0.r > 200 && $0.g < 50 && $0.b < 50 && $0.a > 200 }),
        "\(name) missing red band"
      )
      XCTAssertTrue(
        leftSamples.contains(where: { $0.g > 200 && $0.r < 50 && $0.b < 50 && $0.a > 200 }),
        "\(name) missing green band"
      )
      XCTAssertTrue(
        leftSamples.contains(where: { $0.b > 200 && $0.r < 50 && $0.g < 50 && $0.a > 200 }),
        "\(name) missing blue band"
      )
      for y in [20, 50, 80] {
        let right = pixelRGBA(pixels, width: 100, x: 75, y: y)
        XCTAssertEqual(right.a, 0, "\(name) right side should be masked out at y=\(y)")
      }
    }
    XCTAssertEqual(maxChannelDiff(mt.pixels, ca.pixels), 0)
    #endif
  }

  func testSharedTrackMatteParentInPrecomp() throws {
    let json = """
      {
        "v": "5.7.0", "fr": 30, "ip": 0, "op": 30, "w": 100, "h": 100, "nm": "shared-tp-precomp",
        "assets": [
          {
            "id": "precomp_1",
            "layers": [
              {
                "ind": 1, "ty": 4, "nm": "p-band-red", "tt": 1, "tp": 10, "ip": 0, "op": 30, "st": 0,
                "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[50,20,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
                "shapes": [
                  { "ty": "rc", "d": 1, "s": {"a":0,"k":[100,20]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
                  { "ty": "fl", "c": {"a":0,"k":[1,0,0,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
                ]
              },
              {
                "ind": 2, "ty": 4, "nm": "p-band-green", "tt": 1, "tp": 10, "ip": 0, "op": 30, "st": 0,
                "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[50,50,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
                "shapes": [
                  { "ty": "rc", "d": 1, "s": {"a":0,"k":[100,20]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
                  { "ty": "fl", "c": {"a":0,"k":[0,1,0,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
                ]
              },
              {
                "ind": 3, "ty": 4, "nm": "p-band-blue", "tt": 1, "tp": 10, "ip": 0, "op": 30, "st": 0,
                "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[50,80,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
                "shapes": [
                  { "ty": "rc", "d": 1, "s": {"a":0,"k":[100,20]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
                  { "ty": "fl", "c": {"a":0,"k":[0,0,1,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
                ]
              },
              {
                "ind": 10, "ty": 4, "nm": "p-matte", "td": 1, "ip": 0, "op": 30, "st": 0,
                "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[25,50,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
                "shapes": [
                  { "ty": "rc", "d": 1, "s": {"a":0,"k":[50,100]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
                  { "ty": "fl", "c": {"a":0,"k":[1,1,1,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
                ]
              }
            ]
          }
        ],
        "layers": [
          {
            "ind": 1, "ty": 0, "nm": "holder", "refId": "precomp_1", "w": 100, "h": 100, "ip": 0, "op": 30, "st": 0,
            "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[0,0,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} }
          }
        ]
      }
      """

    let animation = try LottieAnimation.from(data: Data(json.utf8))

    #if os(iOS) || os(macOS)
    let mt = renderPixels(animation: animation, engine: .mainThread, progress: 0.5)
    let ca = renderPixels(animation: animation, engine: .coreAnimation, progress: 0.5)

    for (name, pixels) in [("mainThread", mt.pixels), ("coreAnimation", ca.pixels)] {
      let leftSamples = [20, 50, 80].map { pixelRGBA(pixels, width: 100, x: 25, y: $0) }
      XCTAssertTrue(
        leftSamples.contains(where: { $0.r > 200 && $0.g < 50 && $0.b < 50 && $0.a > 200 }),
        "\(name) missing red band"
      )
      XCTAssertTrue(
        leftSamples.contains(where: { $0.g > 200 && $0.r < 50 && $0.b < 50 && $0.a > 200 }),
        "\(name) missing green band"
      )
      XCTAssertTrue(
        leftSamples.contains(where: { $0.b > 200 && $0.r < 50 && $0.g < 50 && $0.a > 200 }),
        "\(name) missing blue band"
      )
      for y in [20, 50, 80] {
        let right = pixelRGBA(pixels, width: 100, x: 75, y: y)
        XCTAssertEqual(right.a, 0, "\(name) right side should be masked out at y=\(y)")
      }
    }
    XCTAssertEqual(maxChannelDiff(mt.pixels, ca.pixels), 0)

    // Verify dynamic value provider updates all 3 cloned shared matte consumers inside the precomp.
    let positionKeypath = AnimationKeypath(keypath: "holder.p-matte.Transform.Position")
    let updatedMT = renderPixels(
      animation: animation,
      engine: .mainThread,
      progress: 0.5,
      configure: { view in
        XCTAssertEqual(
          view.allHierarchyKeypaths().count(where: { $0 == "holder.p-matte.Transform.Position" }),
          3
        )
        view.setValueProvider(PointValueProvider(CGPoint(x: 75, y: 50)), keypath: positionKeypath)
      }
    )
    let rightSamples = [20, 50, 80].map { pixelRGBA(updatedMT.pixels, width: 100, x: 75, y: $0) }
    XCTAssertTrue(
      rightSamples.contains(where: { $0.r > 200 && $0.g < 50 && $0.b < 50 && $0.a > 200 }),
      "mainThread valueProvider missing red band on right"
    )
    XCTAssertTrue(
      rightSamples.contains(where: { $0.g > 200 && $0.r < 50 && $0.b < 50 && $0.a > 200 }),
      "mainThread valueProvider missing green band on right"
    )
    XCTAssertTrue(
      rightSamples.contains(where: { $0.b > 200 && $0.r < 50 && $0.g < 50 && $0.a > 200 }),
      "mainThread valueProvider missing blue band on right"
    )
    for y in [20, 50, 80] {
      let left = pixelRGBA(updatedMT.pixels, width: 100, x: 25, y: y)
      XCTAssertEqual(left.a, 0, "mainThread valueProvider left side should be masked out at y=\(y)")
    }
    #endif
  }

  func testSharedInvertedTrackMatteParent() throws {
    let json = """
      {
        "v": "5.7.0", "fr": 30, "ip": 0, "op": 30, "w": 100, "h": 100, "nm": "shared-tp-invert",
        "assets": [],
        "layers": [
          {
            "ind": 10, "ty": 4, "nm": "inv-matte", "td": 1, "ip": 0, "op": 30, "st": 0,
            "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[25,50,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
            "shapes": [
              { "ty": "rc", "d": 1, "s": {"a":0,"k":[50,100]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
              { "ty": "fl", "c": {"a":0,"k":[1,1,1,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
            ]
          },
          {
            "ind": 1, "ty": 4, "nm": "inv-red", "tt": 2, "tp": 10, "ip": 0, "op": 30, "st": 0,
            "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[50,25,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
            "shapes": [
              { "ty": "rc", "d": 1, "s": {"a":0,"k":[100,30]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
              { "ty": "fl", "c": {"a":0,"k":[1,0,0,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
            ]
          },
          {
            "ind": 2, "ty": 4, "nm": "inv-blue", "tt": 2, "tp": 10, "ip": 0, "op": 30, "st": 0,
            "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[50,75,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
            "shapes": [
              { "ty": "rc", "d": 1, "s": {"a":0,"k":[100,30]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
              { "ty": "fl", "c": {"a":0,"k":[0,0,1,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
            ]
          }
        ]
      }
      """

    let animation = try LottieAnimation.from(data: Data(json.utf8))

    #if os(iOS) || os(macOS)
    let mt = renderPixels(animation: animation, engine: .mainThread, progress: 0.5)
    let ca = renderPixels(animation: animation, engine: .coreAnimation, progress: 0.5)

    /// Each inverted matte layer must own a distinct InvertedMatteLayer and inputMatte.
    let mtInputMattes = ["inv-red", "inv-blue"].compactMap { name in
      (findLayer(named: name, in: mt.rootLayer)?.mask as? InvertedMatteLayer)?.inputMatte
    }
    XCTAssertEqual(mtInputMattes.count, 2)
    XCTAssertEqual(Set(mtInputMattes.map(ObjectIdentifier.init)).count, 2)

    // Left half (x=25) is masked out; right half (x=75) shows both red and blue bands.
    for (name, pixels) in [("mainThread", mt.pixels), ("coreAnimation", ca.pixels)] {
      for y in [25, 75] {
        let left = pixelRGBA(pixels, width: 100, x: 25, y: y)
        XCTAssertEqual(left.a, 0, "\(name) left side should be masked out at y=\(y)")
      }
      let rightSamples = [25, 75].map { pixelRGBA(pixels, width: 100, x: 75, y: $0) }
      XCTAssertTrue(rightSamples.contains(where: { $0.r > 200 && $0.b < 50 && $0.a > 200 }), "\(name) missing red band")
      XCTAssertTrue(rightSamples.contains(where: { $0.b > 200 && $0.r < 50 && $0.a > 200 }), "\(name) missing blue band")
    }
    XCTAssertEqual(maxChannelDiff(mt.pixels, ca.pixels), 0)
    #endif
  }

  func testTrackMatteParentCyclesAreRejected() throws {
    let cases: [(name: String, json: String)] = [
      (
        "mutual-2-cycle",
        """
        {
          "v": "5.7.0", "fr": 30, "ip": 0, "op": 30, "w": 100, "h": 100, "nm": "cycle-ab",
          "assets": [],
          "layers": [
            {
              "ind": 1, "ty": 4, "nm": "A", "tt": 2, "tp": 2, "ip": 0, "op": 30, "st": 0,
              "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[50,50,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
              "shapes": [
                { "ty": "rc", "d": 1, "s": {"a":0,"k":[100,100]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
                { "ty": "fl", "c": {"a":0,"k":[1,0,0,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
              ]
            },
            {
              "ind": 2, "ty": 4, "nm": "B", "tt": 2, "tp": 1, "ip": 0, "op": 30, "st": 0,
              "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[25,50,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
              "shapes": [
                { "ty": "rc", "d": 1, "s": {"a":0,"k":[50,100]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
                { "ty": "fl", "c": {"a":0,"k":[0,0,1,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
              ]
            }
          ]
        }
        """
      ),
      (
        "shared-plus-2-cycle",
        """
        {
          "v": "5.7.0", "fr": 30, "ip": 0, "op": 30, "w": 100, "h": 100, "nm": "cycle-abd",
          "assets": [],
          "layers": [
            {
              "ind": 3, "ty": 4, "nm": "D", "tt": 2, "tp": 2, "ip": 0, "op": 30, "st": 0,
              "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[50,25,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
              "shapes": [
                { "ty": "rc", "d": 1, "s": {"a":0,"k":[100,30]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
                { "ty": "fl", "c": {"a":0,"k":[0,1,0,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
              ]
            },
            {
              "ind": 2, "ty": 4, "nm": "B", "tt": 2, "tp": 1, "ip": 0, "op": 30, "st": 0,
              "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[25,50,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
              "shapes": [
                { "ty": "rc", "d": 1, "s": {"a":0,"k":[50,100]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
                { "ty": "fl", "c": {"a":0,"k":[0,0,1,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
              ]
            },
            {
              "ind": 1, "ty": 4, "nm": "A", "tt": 2, "tp": 2, "ip": 0, "op": 30, "st": 0,
              "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[50,75,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
              "shapes": [
                { "ty": "rc", "d": 1, "s": {"a":0,"k":[100,30]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
                { "ty": "fl", "c": {"a":0,"k":[1,0,0,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
              ]
            }
          ]
        }
        """
      ),
      (
        "three-cycle",
        """
        {
          "v": "5.7.0", "fr": 30, "ip": 0, "op": 30, "w": 100, "h": 100, "nm": "cycle-abc",
          "assets": [],
          "layers": [
            {
              "ind": 1, "ty": 4, "nm": "A", "tt": 2, "tp": 2, "ip": 0, "op": 30, "st": 0,
              "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[50,50,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
              "shapes": [
                { "ty": "rc", "d": 1, "s": {"a":0,"k":[100,100]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
                { "ty": "fl", "c": {"a":0,"k":[1,0,0,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
              ]
            },
            {
              "ind": 2, "ty": 4, "nm": "B", "tt": 2, "tp": 3, "ip": 0, "op": 30, "st": 0,
              "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[25,50,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
              "shapes": [
                { "ty": "rc", "d": 1, "s": {"a":0,"k":[50,100]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
                { "ty": "fl", "c": {"a":0,"k":[0,1,0,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
              ]
            },
            {
              "ind": 3, "ty": 4, "nm": "C", "tt": 2, "tp": 1, "ip": 0, "op": 30, "st": 0,
              "ks": { "o": {"a":0,"k":100}, "r": {"a":0,"k":0}, "p": {"a":0,"k":[75,50,0]}, "a": {"a":0,"k":[0,0,0]}, "s": {"a":0,"k":[100,100,100]} },
              "shapes": [
                { "ty": "rc", "d": 1, "s": {"a":0,"k":[50,100]}, "p": {"a":0,"k":[0,0]}, "r": {"a":0,"k":0}, "nm": "Rect" },
                { "ty": "fl", "c": {"a":0,"k":[0,0,1,1]}, "o": {"a":0,"k":100}, "r": 1, "nm": "Fill" }
              ]
            }
          ]
        }
        """
      ),
    ]

    for (name, json) in cases {
      let animation = try LottieAnimation.from(data: Data(json.utf8))
      let pairing = animation.layers.reversed().resolveTrackMattes()

      // Verify zero cycles exist anywhere in `matteOffsets`.
      for start in pairing.matteOffsets.keys {
        var visited = Set<Int>()
        var cursor: Int? = start
        while let current = cursor {
          XCTAssertTrue(visited.insert(current).inserted, "\(name) contains track matte cycle at offset \(current)")
          cursor = pairing.matteOffsets[current]
        }
      }

      #if os(iOS) || os(macOS)
      // Verify rendering succeeds cleanly without stack overflow or mask cycles in both engines.
      _ = renderPixels(animation: animation, engine: .mainThread, progress: 0.5)
      _ = renderPixels(animation: animation, engine: .coreAnimation, progress: 0.5)
      #endif
    }
  }

  // MARK: Private

  #if os(iOS) || os(macOS)
  private func renderPixels(
    animation: LottieAnimation,
    engine: RenderingEngineOption,
    progress: CGFloat,
    configure: ((LottieAnimationView) -> Void)? = nil
  ) -> (pixels: [UInt8], rootLayer: CALayer) {
    let width = Int(animation.bounds.width)
    let height = Int(animation.bounds.height)
    let view = LottieAnimationView(
      animation: animation,
      configuration: LottieConfiguration(renderingEngine: engine)
    )
    view.backgroundBehavior = .continuePlaying
    view.frame = animation.bounds
    configure?(view)

    #if os(iOS)
    let window = UIWindow(frame: animation.bounds)
    window.isHidden = false
    window.addSubview(view)
    view.layoutIfNeeded()
    #elseif os(macOS)
    let window = NSWindow(
      contentRect: animation.bounds,
      styleMask: [.borderless],
      backing: .buffered,
      defer: false
    )
    view.wantsLayer = true
    window.contentView?.addSubview(view)
    view.layoutSubtreeIfNeeded()
    #endif

    view.currentProgress = progress
    #if os(iOS)
    view.layoutIfNeeded()
    #elseif os(macOS)
    view.layoutSubtreeIfNeeded()
    #endif
    CATransaction.flush()
    CATransaction.flush()

    var buffer = [UInt8](repeating: 0, count: width * height * 4)
    let context = CGContext(
      data: &buffer,
      width: width,
      height: height,
      bitsPerComponent: 8,
      bytesPerRow: width * 4,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    #if os(iOS)
    let rootLayer = view.layer
    #elseif os(macOS)
    let rootLayer = view.layer!
    #endif
    (rootLayer.presentation() ?? rootLayer).render(in: context)
    return (buffer, rootLayer)
  }

  private func findLayer(
    named name: String,
    in layer: CALayer,
    includeMasks: Bool = true
  ) -> CALayer? {
    if layer.name == name {
      return layer
    }
    if
      includeMasks,
      let mask = layer.mask,
      let found = findLayer(named: name, in: mask, includeMasks: includeMasks)
    {
      return found
    }
    for sublayer in layer.sublayers ?? [] {
      if let found = findLayer(named: name, in: sublayer, includeMasks: includeMasks) {
        return found
      }
    }
    return nil
  }

  private func pixelRGBA(
    _ pixels: [UInt8],
    width: Int,
    x: Int,
    y: Int
  ) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
    let offset = (y * width + x) * 4
    return (pixels[offset], pixels[offset + 1], pixels[offset + 2], pixels[offset + 3])
  }

  private func maxChannelDiff(_ a: [UInt8], _ b: [UInt8]) -> Int {
    var maxDiff = 0
    for i in stride(from: 0, to: min(a.count, b.count), by: 4) {
      let diff = max(
        abs(Int(a[i]) - Int(b[i])),
        abs(Int(a[i + 1]) - Int(b[i + 1])),
        abs(Int(a[i + 2]) - Int(b[i + 2])),
        abs(Int(a[i + 3]) - Int(b[i + 3]))
      )
      if diff > maxDiff {
        maxDiff = diff
      }
    }
    return maxDiff
  }
  #endif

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
