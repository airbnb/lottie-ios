//
//  ShapeContainerLayer.swift
//  lottie-swift
//
//  Created by Brandon Withrow on 1/30/19.
//

import QuartzCore

/// The base layer that holds Shapes and Shape Renderers
class ShapeContainerLayer: CALayer {

  // MARK: Lifecycle

  override init() {
    super.init()
    actions = [
      "position": NSNull(),
      "bounds": NSNull(),
      "anchorPoint": NSNull(),
      "transform": NSNull(),
      "opacity": NSNull(),
      "hidden": NSNull(),
      "sublayers": NSNull(),
    ]
  }

  required init?(coder _: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override init(layer: Any) {
    guard let layer = layer as? ShapeContainerLayer else {
      fatalError("init(layer:) wrong class.")
    }
    super.init(layer: layer)
  }

  // MARK: Internal

  private(set) var renderLayers = [ShapeContainerLayer]()

  /// The layer that this layer copies, if it was created by `makeMirror()`
  fileprivate(set) var mirroredLayer: ShapeContainerLayer?

  /// Whether new render layers are placed in front of the existing render layers, instead of behind them
  var insertsRenderLayersInFront = false

  var renderScale: CGFloat = 1 {
    didSet {
      updateRenderScale()
    }
  }

  func insertRenderLayer(_ layer: ShapeContainerLayer) {
    renderLayers.append(layer)
    if layer.renderScale != renderScale {
      layer.renderScale = renderScale
    }
    if insertsRenderLayersInFront {
      addSublayer(layer)
    } else {
      insertSublayer(layer, at: 0)
    }
  }

  /// Creates a layer that shows the same content as this layer, without evaluating any nodes.
  ///  - `markRenderUpdates` has to be called on this layer before it is called on the mirror.
  final func makeMirror() -> ShapeContainerLayer {
    let mirror = makeEmptyMirror()
    mirror.mirroredLayer = self
    return mirror
  }

  func makeEmptyMirror() -> ShapeContainerLayer {
    ShapeContainerLayer()
  }

  func markRenderUpdates(forFrame: CGFloat) {
    updateFromMirroredLayer()
    if hasRenderUpdate(forFrame: forFrame) {
      rebuildContents(forFrame: forFrame)
    }
    guard isHidden == false else { return }
    for renderLayer in renderLayers {
      renderLayer.markRenderUpdates(forFrame: forFrame)
    }
  }

  func hasRenderUpdate(forFrame _: CGFloat) -> Bool {
    false
  }

  func rebuildContents(forFrame _: CGFloat) {
    /// Override
  }

  func updateRenderScale() {
    contentsScale = renderScale
    for renderLayer in renderLayers {
      renderLayer.renderScale = renderScale
    }
  }

  // MARK: Private

  private func updateFromMirroredLayer() {
    guard let mirroredLayer else { return }
    transform = mirroredLayer.transform
    opacity = mirroredLayer.opacity
    isHidden = mirroredLayer.isHidden
    insertsRenderLayersInFront = mirroredLayer.insertsRenderLayersInFront
    for newRenderLayer in mirroredLayer.renderLayers.dropFirst(renderLayers.count) {
      insertRenderLayer(newRenderLayer.makeMirror())
    }
  }

}
