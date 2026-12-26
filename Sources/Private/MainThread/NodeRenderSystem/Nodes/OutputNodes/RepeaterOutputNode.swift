//
//  RepeaterOutputNode.swift
//  Lottie
//
//  Created by Chinmay Jha on 12/24/26.
//

import QuartzCore

/// Combines the copies of the upstream path that a repeater makes, for the nodes after the repeater
final class RepeaterOutputNode: NodeOutput {

  // MARK: Lifecycle

  init(parent: NodeOutput?) {
    self.parent = parent
  }

  // MARK: Internal

  let parent: NodeOutput?

  private(set) var outputPath: CGPath? = nil

  var isEnabled = true {
    didSet {
      needsUpdate = true
    }
  }

  /// The transform of each copy
  var copyTransforms = [CATransform3D]() {
    didSet {
      needsUpdate = true
    }
  }

  func hasOutputUpdates(_ forFrame: CGFloat) -> Bool {
    _ = parent?.hasOutputUpdates(forFrame)

    if needsUpdate || parent?.outputPath !== parentPath {
      needsUpdate = false
      parentPath = parent?.outputPath
      outputPath = isEnabled ? makeRepeatedPath() : parentPath
      lastUpdateFrame = forFrame
    }

    return lastUpdateFrame == forFrame
  }

  // MARK: Private

  private var needsUpdate = true
  private var lastUpdateFrame: CGFloat?

  /// The upstream path that `outputPath` was made from
  private var parentPath: CGPath?

  private func makeRepeatedPath() -> CGPath {
    let repeatedPath = CGMutablePath()
    if let parentPath {
      for copyTransform in copyTransforms {
        repeatedPath.addPath(parentPath, transform: CATransform3DGetAffineTransform(copyTransform))
      }
    }
    return repeatedPath
  }
}
