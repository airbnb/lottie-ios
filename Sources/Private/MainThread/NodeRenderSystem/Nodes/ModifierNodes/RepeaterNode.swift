//
//  RepeaterNode.swift
//  Lottie
//
//  Created by Chinmay Jha on 12/24/26.
//

import QuartzCore

// MARK: - RepeaterNodeProperties

final class RepeaterNodeProperties: NodePropertyMap, KeypathSearchable {

  // MARK: Lifecycle

  init(repeater: Repeater) {
    keypathName = repeater.name
    copies = NodeProperty(provider: KeyframeInterpolator(keyframes: repeater.copies.keyframes))
    offset = NodeProperty(provider: KeyframeInterpolator(keyframes: repeater.offset.keyframes))
    anchor = NodeProperty(provider: KeyframeInterpolator(keyframes: repeater.anchorPoint.keyframes))
    position = NodeProperty(provider: KeyframeInterpolator(keyframes: repeater.position.keyframes))
    scale = NodeProperty(provider: KeyframeInterpolator(keyframes: repeater.scale.keyframes))
    rotationX = NodeProperty(provider: KeyframeInterpolator(keyframes: repeater.rotationX.keyframes))
    rotationY = NodeProperty(provider: KeyframeInterpolator(keyframes: repeater.rotationY.keyframes))
    rotationZ = NodeProperty(provider: KeyframeInterpolator(keyframes: repeater.rotationZ.keyframes))
    startOpacity = NodeProperty(provider: KeyframeInterpolator(keyframes: repeater.startOpacity.keyframes))
    endOpacity = NodeProperty(provider: KeyframeInterpolator(keyframes: repeater.endOpacity.keyframes))
    keypathProperties = [
      "Copies": copies,
      "Offset": offset,
      "Anchor Point": anchor,
      PropertyName.position.rawValue: position,
      PropertyName.scale.rawValue: scale,
      PropertyName.rotation.rawValue: rotationZ,
      "Rotation X": rotationX,
      "Rotation Y": rotationY,
      "Rotation Z": rotationZ,
      "Start Opacity": startOpacity,
      "End Opacity": endOpacity,
    ]
    properties = Array(keypathProperties.values)
  }

  // MARK: Internal

  let keypathName: String
  let keypathProperties: [String: AnyNodeProperty]
  let properties: [AnyNodeProperty]

  let copies: NodeProperty<LottieVector1D>
  let offset: NodeProperty<LottieVector1D>
  let anchor: NodeProperty<LottieVector3D>
  let position: NodeProperty<LottieVector3D>
  let scale: NodeProperty<LottieVector3D>
  let rotationX: NodeProperty<LottieVector1D>
  let rotationY: NodeProperty<LottieVector1D>
  let rotationZ: NodeProperty<LottieVector1D>
  let startOpacity: NodeProperty<LottieVector1D>
  let endOpacity: NodeProperty<LottieVector1D>

  var copyCount: Int {
    // `Int(_:)` crashes for infinite, NaN and very large values
    max(0, Int(exactly: copies.value.value.rounded(.towardZero)) ?? 0)
  }

  func transform(forCopyAt index: Int) -> CATransform3D {
    let amount = CGFloat(index) + offset.value.cgFloatValue
    let anchorPoint = anchor.value.pointValue
    let positionOffset = position.value.pointValue
    let scaleFactor = scale.value.sizeValue
    return CATransform3D.makeTransform(
      anchor: anchorPoint,
      position: CGPoint(
        x: anchorPoint.x + positionOffset.x * amount,
        y: anchorPoint.y + positionOffset.y * amount
      ),
      scale: CGSize(
        width: repeatedScale(scaleFactor.width, amount: amount),
        height: repeatedScale(scaleFactor.height, amount: amount)
      ),
      rotationX: rotationX.value.cgFloatValue * amount,
      rotationY: rotationY.value.cgFloatValue * amount,
      rotationZ: rotationZ.value.cgFloatValue * amount,
      skew: nil,
      skewAxis: nil
    )
  }

  /// The opacity changes linearly from `startOpacity` for the first copy to `endOpacity` for the last copy
  func opacity(forCopyAt index: Int) -> Float {
    let progress = copyCount > 1 ? CGFloat(index) / CGFloat(copyCount - 1) : 0
    let start = startOpacity.value.cgFloatValue
    let end = endOpacity.value.cgFloatValue
    return Float((start + (end - start) * progress) * 0.01)
  }

  // MARK: Private

  /// Applies the scale percentage `amount` times
  private func repeatedScale(_ percentage: CGFloat, amount: CGFloat) -> CGFloat {
    // `pow` returns NaN for a negative base with a fractional exponent
    let magnitude = pow(abs(percentage) * 0.01, amount) * 100
    guard magnitude.isFinite else { return 0 }
    let isFlipped = percentage < 0 && floor(amount).truncatingRemainder(dividingBy: 2) != 0
    return isFlipped ? -magnitude : magnitude
  }
}

// MARK: - RepeaterNode

/// Draws several transformed copies of all of the previous items in its group.
///  - The previous nodes are only evaluated once. Each copy is a layer that shows their output.
final class RepeaterNode: AnimatorNode {

  // MARK: Lifecycle

  init(parentNode: AnimatorNode?, repeater: Repeater, renderContainers: [ShapeContainerLayer]) {
    self.parentNode = parentNode
    properties = RepeaterNodeProperties(repeater: repeater)
    repeaterOutput = RepeaterOutputNode(parent: parentNode?.outputNode)
    container.insertsRenderLayersInFront = repeater.composite == .above

    for renderContainer in renderContainers {
      contentLayer.insertRenderLayer(renderContainer)
    }
    let firstCopy = ShapeContainerLayer()
    firstCopy.insertRenderLayer(contentLayer)
    container.insertRenderLayer(firstCopy)
  }

  // MARK: Internal

  let properties: RepeaterNodeProperties
  let repeaterOutput: RepeaterOutputNode
  let container = ShapeContainerLayer()

  let parentNode: AnimatorNode?
  var hasLocalUpdates = false
  var hasUpstreamUpdates = false
  var lastUpdateFrame: CGFloat? = nil

  var propertyMap: NodePropertyMap & KeypathSearchable {
    properties
  }

  var outputNode: NodeOutput {
    repeaterOutput
  }

  var isEnabled = true {
    didSet {
      repeaterOutput.isEnabled = isEnabled
      updateCopies()
    }
  }

  func rebuildOutputs(frame _: CGFloat) {
    repeaterOutput.copyTransforms = (0..<properties.copyCount).map(properties.transform(forCopyAt:))
    updateCopies()
  }

  // MARK: Private

  /// The layer with the render containers of the previous items. This is part of the first copy.
  private let contentLayer = ShapeContainerLayer()

  private func updateCopies() {
    guard !contentLayer.renderLayers.isEmpty else { return }
    let copyTransforms = isEnabled ? repeaterOutput.copyTransforms : [CATransform3DIdentity]

    while container.renderLayers.count < copyTransforms.count {
      let copy = ShapeContainerLayer()
      copy.insertRenderLayer(contentLayer.makeMirror())
      container.insertRenderLayer(copy)
    }

    for (index, copy) in container.renderLayers.enumerated() {
      let isVisible = index < copyTransforms.count
      // The content of a hidden layer isn't updated. The other copies need the content
      // of the first copy to be up to date, so the first copy is only made transparent.
      copy.isHidden = !isVisible && index > 0
      copy.opacity = isVisible ? (isEnabled ? properties.opacity(forCopyAt: index) : 1) : 0
      if isVisible {
        copy.transform = copyTransforms[index]
      }
    }
  }
}
