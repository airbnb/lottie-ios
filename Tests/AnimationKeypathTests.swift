// Created by Cal Stephens on 1/24/22.
// Copyright © 2022 Airbnb Inc. All rights reserved.

import SnapshotTesting
import XCTest

@testable import Lottie

@MainActor
final class AnimationKeypathTests: XCTestCase {

  // MARK: Internal

  func testMainThreadEngineKeypathLogging() async {
    for animationKeypathTestAnimation in animationKeypathTestAnimations {
      await snapshotHierarchyKeypaths(
        animationName: animationKeypathTestAnimation,
        configuration: LottieConfiguration(renderingEngine: .mainThread)
      )
    }
  }

  func testCoreAnimationEngineKeypathLogging() async {
    for animationKeypathTestAnimation in animationKeypathTestAnimations {
      await snapshotHierarchyKeypaths(
        animationName: animationKeypathTestAnimation,
        configuration: LottieConfiguration(renderingEngine: .coreAnimation)
      )
    }
  }

  func testKeypathMatches() {
    let keypath = AnimationKeypath(keypath: "Layer.Shape Group.Stroke 1.Color")

    XCTAssertTrue(keypath.matches("Layer.Shape Group.Stroke 1.Color"))
    XCTAssertTrue(keypath.matches("**.Color"))
    XCTAssertTrue(keypath.matches("**.Stroke 1.Color"))
    XCTAssertTrue(keypath.matches("**.Shape Group.Stroke 1.Color"))
    XCTAssertTrue(keypath.matches("Layer.**.Color"))
    XCTAssertTrue(keypath.matches("Layer.Shape Group.*.Color"))
    XCTAssertTrue(keypath.matches("Layer.*.*.Color"))
    XCTAssertTrue(keypath.matches("**"))
    XCTAssertTrue(keypath.matches("Layer.**"))
    XCTAssertTrue(keypath.matches("Layer.**.Color"))
    XCTAssertTrue(keypath.matches("Layer.**.Shape Group.**"))
    XCTAssertTrue(keypath.matches("**.Layer.Shape Group.Stroke 1.Color"))
    XCTAssertTrue(keypath.matches("**.Layer.Shape Group.Stroke 1.**.Color"))

    XCTAssertFalse(keypath.matches("Layer.*.Color"))
    XCTAssertFalse(keypath.matches("*.Layer.Shape Group.Stroke 1.Color"))
    XCTAssertFalse(keypath.matches("*.Layer.Shape Group.Stroke 1.*.Color"))
    XCTAssertFalse(keypath.matches("Layer.Shape Group.Stroke 1.Color.*"))
    XCTAssertFalse(keypath.matches("Layer.Shape Group.Stroke 1.Color.**"))

    let keypath2 = AnimationKeypath(keypath: "pin.Group 1.fill-primary.Color")
    XCTAssertTrue(keypath2.matches("**.*primary.**.Color"))
    XCTAssertTrue(keypath2.matches("**.*primary.Color"))
    XCTAssertFalse(keypath2.matches("*primary.**.Color"))

    let keypath3 = AnimationKeypath(keypath: "fill-primary.Stroke 1.Color")
    XCTAssertTrue(keypath3.matches("**.*primary.**.Color"))
    XCTAssertFalse(keypath3.matches("**.*primary.Color"))
    XCTAssertTrue(keypath3.matches("*primary.**.Color"))

    let keypath4 = AnimationKeypath(keypath: "Ellipse 1-composition.Ellipse 1-stroke.Ellipse 1-stroke.Stroke 1.Color")
    XCTAssertTrue(keypath4.matches("**.Stroke 1.**.Color"))
    XCTAssertTrue(keypath4.matches("**.Stroke 1.Color"))
    XCTAssertFalse(keypath4.matches("**.Stroke 1.*.Color"))
  }

  func testKeypathMatchesNamesWithRegexCharacters() {
    let keypath = AnimationKeypath(keypath: "Icon (2).Group [1].Fill+.Color")

    XCTAssertTrue(keypath.matches("Icon (2).Group [1].Fill+.Color"))
    XCTAssertTrue(keypath.matches("**.Group [1].Fill+.Color"))
    XCTAssertTrue(keypath.matches("Icon (2).**.Color"))
    XCTAssertTrue(keypath.matches("Icon (2).*.*.Color"))
    XCTAssertTrue(keypath.matches("Icon (*).Group [*].*+.Color"))
    XCTAssertTrue(AnimationKeypath(keypath: "Icon [2.Fill.Color").matches("Icon [2.Fill.Color"))

    XCTAssertFalse(AnimationKeypath(keypath: "Icon 2.Fill.Color").matches("Icon (2).Fill.Color"))
    XCTAssertFalse(AnimationKeypath(keypath: "Group 1.Fill.Color").matches("Group [1].Fill.Color"))
    XCTAssertFalse(AnimationKeypath(keypath: "Icon.Filllll.Color").matches("Icon.Fill+.Color"))
  }

  func testEqualsKeypathWildcardNoOverlap() {
    XCTAssertFalse("ab*bc".equalsKeypath("abc"))
    XCTAssertFalse("a*a".equalsKeypath("a"))
    XCTAssertFalse("Layer*Layer".equalsKeypath("Layer"))

    XCTAssertTrue("ab*bc".equalsKeypath("abbc"))
    XCTAssertTrue("ab*bc".equalsKeypath("abXbc"))
    XCTAssertTrue("a*a".equalsKeypath("aa"))
    XCTAssertTrue("Layer*Layer".equalsKeypath("Layer-Layer"))
  }

  func testInlineWildcardMatchesEmptySubstring() {
    let keypath = AnimationKeypath(keypath: "Layer.Fill.Color")

    XCTAssertTrue(keypath.matches("Layer.Fill*.Color"))
    XCTAssertTrue(keypath.matches("Layer.*Fill.Color"))
    XCTAssertTrue(keypath.matches("Layer.Fi*ll.Color"))
    XCTAssertTrue(keypath.matches("**.Fi*ll.Color"))
    XCTAssertFalse(keypath.matches("Layer.Fil*ll.Color"))
    XCTAssertFalse(keypath.matches("Lay*ll.Color"))
    XCTAssertFalse(AnimationKeypath(keypath: "Layer..Color").matches("Layer.*.Color"))
  }

  func testDoubleWildcardMatchesWholeKeys() {
    let keypath = AnimationKeypath(keypath: "Layer.Background Fill 1.Color")

    XCTAssertTrue(keypath.matches("**.Background Fill 1.Color"))
    XCTAssertTrue(keypath.matches("**.Layer.**.Color"))
    XCTAssertTrue(keypath.matches("Layer.**.Background Fill 1.Color"))

    XCTAssertFalse(keypath.matches("**.Fill 1.Color"))
    XCTAssertFalse(keypath.matches("**.1.Color"))
    XCTAssertFalse(keypath.matches("Layer.**.Fill 1.Color"))
    XCTAssertFalse(keypath.matches("**.ayer.**.Color"))
    XCTAssertFalse(AnimationKeypath(keypath: "Big Layer.Fill 1.Color").matches("**.Layer.**.Color"))
    XCTAssertFalse(AnimationKeypath(keypath: "Layer.Stroke 1.Stroke Width").matches("**.Width"))
  }

  func testLayerForKeypath() {
    let animationView = LottieAnimationView(
      animation: Samples.animation(named: "Boat_Loader"),
      configuration: LottieConfiguration(renderingEngine: .mainThread)
    )

    XCTAssertNotNil(animationView.animationLayer?.layer(for: "Success.FishComplete.Fish1Tail 7"))
    XCTAssertNotNil(animationView.animationLayer?.layer(for: "Success.FishComplete"))
    XCTAssertNotNil(animationView.animationLayer?.layer(for: "Success"))
    XCTAssertNotNil(animationView.animationLayer?.layer(for: "Success.*.Fish1Tail 7"))
  }

  func testLayerForKeypathWithFuzzyWildcard() throws {
    let animationView = LottieAnimationView(
      animation: Samples.animation(named: "Boat_Loader"),
      configuration: LottieConfiguration(renderingEngine: .mainThread)
    )

    let animationLayer = try XCTUnwrap(animationView.animationLayer)
    let fishLayer = try XCTUnwrap(animationLayer.layer(for: "Success.FishComplete"))
    let tailLayer = try XCTUnwrap(animationLayer.layer(for: "Success.FishComplete.Fish1Tail 7"))

    XCTAssertIdentical(animationLayer.layer(for: "**.FishComplete"), fishLayer)
    XCTAssertIdentical(animationLayer.layer(for: "**.Fish1Tail 7"), tailLayer)
    XCTAssertIdentical(animationLayer.layer(for: "Success.**.Fish1Tail 7"), tailLayer)
    XCTAssertIdentical(animationLayer.layer(for: "**.*.Fish1Tail 7"), tailLayer)
    XCTAssertNil(animationLayer.layer(for: "**.Fish1Tail 7.FishComplete"))
  }

  func testAnimatorNodesForKeypathWithNestedGroupsWithSameName() throws {
    let animationView = LottieAnimationView(
      animation: Samples.animation(named: "Issues/issue_1664"),
      configuration: LottieConfiguration(renderingEngine: .mainThread)
    )

    let animationLayer = try XCTUnwrap(animationView.animationLayer)
    let fillNode = try XCTUnwrap(animationLayer.animatorNodes(for: "card_depth.base_color.card_depth.Fill 1")?.first)

    // The "card_depth" layer contains another "card_depth" group further down
    let foundNodes = try XCTUnwrap(animationLayer.animatorNodes(for: "**.card_depth.Fill 1"))
    XCTAssertEqual(foundNodes.count, 1)
    XCTAssertIdentical(foundNodes.first, fillNode)

    // "*" matches exactly one key, so it doesn't search further down
    XCTAssertNil(animationLayer.animatorNodes(for: "*.card_depth.Fill 1"))
  }

  func testKeypathWithSeveralFuzzyWildcardsFindsEachResultOnce() throws {
    // 20 nested groups with the same name
    var outerGroup: GroupNode?
    for _ in 0..<20 {
      let tree = NodeTree()
      tree.childrenNodes = outerGroup.map { [$0] } ?? []
      outerGroup = GroupNode(name: "A", parentNode: nil, tree: tree)
    }

    let group = try XCTUnwrap(outerGroup)
    let wildcards = String(repeating: "**.A.", count: 6)

    // The last "A" key can match all groups except the ones that the "A" keys before it need
    let nodes = try XCTUnwrap(group.animatorNodes(for: AnimationKeypath(keypath: wildcards + "**.A")))
    XCTAssertEqual(nodes.count, 14)
    XCTAssertEqual(Set(nodes.map { ObjectIdentifier($0) }).count, 14)

    let properties = try XCTUnwrap(group.nodeProperties(for: AnimationKeypath(keypath: wildcards + "Opacity")))
    XCTAssertEqual(properties.count, 15)

    // A group can match both as the "A" key and as a node of the second wildcard
    let propertiesOfAllGroups = try XCTUnwrap(group.nodeProperties(for: "**.A.**.Opacity"))
    XCTAssertEqual(propertiesOfAllGroups.count, 20)
  }

  func testKeypathWithSeveralFuzzyWildcardsSearchesEachNodeOnce() {
    // 10 nested nodes with the same name, and a keypath that matches none of them
    let nodes = (0..<10).map { _ in SearchCountingNode() }
    for (parent, child) in zip(nodes, nodes.dropFirst()) {
      parent.children = [child]
    }

    let keypath = AnimationKeypath(keypath: String(repeating: "**.A.", count: 4) + "None")
    XCTAssertNil(nodes[0].nodeProperties(for: keypath))
    XCTAssertNil(nodes[0].animatorNodes(for: keypath))
    XCTAssertNil(nodes[0].layer(for: keypath))

    // Each of the three searches can visit a node once for each number of remaining keys,
    // and a visit reads the children at most twice
    let limit = 3 * 2 * keypath.keys.count
    for node in nodes {
      XCTAssertLessThanOrEqual(node.childKeypathsReadCount, limit)
    }
  }

  /// The Core Animation engine supports a subset of the keypaths supported by the Main Thread engine.
  /// All keypaths that are supported in the Core Animation engine should also be supported by the Main Thread engine.
  func testCoreAnimationEngineKeypathCompatibility() async {
    for animationName in animationKeypathTestAnimations {
      let mainThreadKeypaths = Set(await hierarchyKeypaths(
        animationName: animationName,
        configuration: .init(renderingEngine: .mainThread)
      ))

      let coreAnimationKeypaths = await hierarchyKeypaths(
        animationName: animationName,
        configuration: .init(renderingEngine: .coreAnimation)
      )

      for coreAnimationKeypath in coreAnimationKeypaths {
        XCTAssert(
          mainThreadKeypaths.contains(coreAnimationKeypath),
          """
          [\(animationName)] "\(coreAnimationKeypath)" from Core Animation rendering engine \
          is not supported in Main Thread rendering engine
          """
        )
      }
    }
  }

  override func setUp() {
    LottieLogger.shared = .printToConsole
  }

  override func tearDown() {
    LottieLogger.shared = LottieLogger()
  }

  // MARK: Private

  /// A node named "A" that counts how many times a keypath search reads its children
  private final class SearchCountingNode: KeypathSearchable {
    let keypathName = "A"
    let keypathProperties = [String: AnyNodeProperty]()
    let keypathLayer: CALayer? = nil

    var children = [KeypathSearchable]()
    private(set) var childKeypathsReadCount = 0

    var childKeypaths: [KeypathSearchable] {
      childKeypathsReadCount += 1
      return children
    }
  }

  /// All of the sample animations with custom value providers defined in `SnapshotConfiguration.swift`
  /// should also participate in more in-depth tests for `AnimationKeypath` generation.
  private var animationKeypathTestAnimations: [String] {
    Samples.sampleAnimationNames.filter { sampleAnimationName in
      !SnapshotConfiguration.forSample(named: sampleAnimationName).customValueProviders.isEmpty
    }
  }

  private func snapshotHierarchyKeypaths(
    animationName: String,
    configuration: LottieConfiguration,
    function: String = #function,
    line: UInt = #line
  ) async {
    let hierarchyKeypaths = await hierarchyKeypaths(animationName: animationName, configuration: configuration)

    assertSnapshot(
      matching: hierarchyKeypaths.sorted().joined(separator: "\n"),
      as: .description,
      named: animationName,
      testName: function,
      line: line
    )
  }

  private func hierarchyKeypaths(animationName: String, configuration: LottieConfiguration) async -> [String] {
    let animationView = await SnapshotConfiguration.makeAnimationView(
      for: animationName,
      configuration: configuration
    )
    return animationView?.allHierarchyKeypaths() ?? []
  }

}
