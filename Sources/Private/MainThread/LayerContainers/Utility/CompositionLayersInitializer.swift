//
//  CompositionLayersInitializer.swift
//  lottie-swift
//
//  Created by Brandon Withrow on 1/25/19.
//

import CoreGraphics
import Foundation

extension [LayerModel] {

  func initializeCompositionLayers(
    assetLibrary: AssetLibrary?,
    layerImageProvider: LayerImageProvider,
    layerTextProvider: LayerTextProvider,
    layerFontProvider: LayerFontProvider,
    textProvider: AnimationKeypathTextProvider,
    fontProvider: AnimationFontProvider,
    frameRate: CGFloat,
    rootAnimationLayer: MainThreadAnimationLayer?
  ) -> [CompositionLayer] {
    var compositionLayers = [CompositionLayer]()
    var layerMap = [Int: CompositionLayer]()

    /// Organize the assets into a dictionary of [ID : ImageAsset]
    var childLayers = [LayerModel]()

    for layer in self {
      let compositionLayer = layer.makeCompositionLayer(
        assetLibrary: assetLibrary,
        layerImageProvider: layerImageProvider,
        layerTextProvider: layerTextProvider,
        layerFontProvider: layerFontProvider,
        textProvider: textProvider,
        fontProvider: fontProvider,
        frameRate: frameRate,
        rootAnimationLayer: rootAnimationLayer
      )
      compositionLayers.append(compositionLayer)
      layerMap[layer.index] = compositionLayer
      if layer.parent != nil {
        childLayers.append(layer)
      }
    }

    /// Now link children with their parents
    for layerModel in childLayers {
      if let parentID = layerModel.parent {
        let childLayer = layerMap[layerModel.index]
        let parentLayer = layerMap[parentID]
        childLayer?.transformNode.parentNode = parentLayer?.transformNode
      }
    }

    return compositionLayers
  }

  /// Applies resolved track mattes to `compositionLayers`, creating an independent
  /// `CompositionLayer` clone whenever multiple matted layers share the same matte
  /// source (since a `CALayer` can only be attached as a single layer's `mask`, and
  /// `InvertedMatteLayer` owns a single `layerDelegate`).
  ///
  /// Returns any additional matte clone layers that must be added to `animationLayers`
  /// (and image/text provider tracking) so they stay updated each frame.
  func applyTrackMattes(
    _ trackMattes: TrackMattePairing,
    to compositionLayers: [CompositionLayer],
    bounds: CGRect,
    assetLibrary: AssetLibrary?,
    layerImageProvider: LayerImageProvider,
    layerTextProvider: LayerTextProvider,
    layerFontProvider: LayerFontProvider,
    textProvider: AnimationKeypathTextProvider,
    fontProvider: AnimationFontProvider,
    frameRate: CGFloat,
    rootAnimationLayer: MainThreadAnimationLayer?
  ) -> (
    extraLayers: [CompositionLayer],
    extraImageLayers: [ImageCompositionLayer],
    extraTextLayers: [TextCompositionLayer]
  ) {
    var usedMatteOffsets = Set<Int>()
    var extraLayers = [CompositionLayer]()
    var extraImageLayers = [ImageCompositionLayer]()
    var extraTextLayers = [TextCompositionLayer]()

    func cloneMatteLayer(at matteOffset: Int, visited: Set<Int>) -> CompositionLayer {
      let originalMatte = compositionLayers[matteOffset]
      let matteCopy = self[matteOffset].makeCompositionLayer(
        assetLibrary: assetLibrary,
        layerImageProvider: layerImageProvider,
        layerTextProvider: layerTextProvider,
        layerFontProvider: layerFontProvider,
        textProvider: textProvider,
        fontProvider: fontProvider,
        frameRate: frameRate,
        rootAnimationLayer: rootAnimationLayer
      )
      matteCopy.bounds = bounds
      matteCopy.transformNode.parentNode = originalMatte.transformNode.parentNode
      extraLayers.append(matteCopy)
      if let imageLayer = matteCopy as? ImageCompositionLayer {
        extraImageLayers.append(imageLayer)
      }
      if let textLayer = matteCopy as? TextCompositionLayer {
        extraTextLayers.append(textLayer)
      }
      if
        let nestedMatteOffset = trackMattes.matteOffsets[matteOffset],
        !visited.contains(nestedMatteOffset)
      {
        var nextVisited = visited
        nextVisited.insert(matteOffset)
        matteCopy.matteLayer = cloneMatteLayer(at: nestedMatteOffset, visited: nextVisited)
      }
      return matteCopy
    }

    for layerOffset in compositionLayers.indices {
      guard let matteOffset = trackMattes.matteOffsets[layerOffset] else { continue }
      if usedMatteOffsets.insert(matteOffset).inserted {
        compositionLayers[layerOffset].matteLayer = compositionLayers[matteOffset]
      } else {
        compositionLayers[layerOffset].matteLayer = cloneMatteLayer(
          at: matteOffset,
          visited: [layerOffset]
        )
      }
    }

    return (extraLayers, extraImageLayers, extraTextLayers)
  }

}

extension LayerModel {

  /// Creates the Main Thread `CompositionLayer` corresponding to this layer model.
  fileprivate func makeCompositionLayer(
    assetLibrary: AssetLibrary?,
    layerImageProvider: LayerImageProvider,
    layerTextProvider: LayerTextProvider,
    layerFontProvider: LayerFontProvider,
    textProvider: AnimationKeypathTextProvider,
    fontProvider: AnimationFontProvider,
    frameRate: CGFloat,
    rootAnimationLayer: MainThreadAnimationLayer?
  ) -> CompositionLayer {
    if hidden == true {
      NullCompositionLayer(layer: self)
    } else if let shapeLayer = self as? ShapeLayerModel {
      ShapeCompositionLayer(shapeLayer: shapeLayer)
    } else if let solidLayer = self as? SolidLayerModel {
      SolidCompositionLayer(solid: solidLayer)
    } else if
      let precompLayer = self as? PreCompLayerModel,
      let assetLibrary,
      let precompAsset = assetLibrary.precompAssets[precompLayer.referenceID]
    {
      PreCompositionLayer(
        precomp: precompLayer,
        asset: precompAsset,
        layerImageProvider: layerImageProvider,
        layerTextProvider: layerTextProvider,
        layerFontProvider: layerFontProvider,
        textProvider: textProvider,
        fontProvider: fontProvider,
        assetLibrary: assetLibrary,
        frameRate: frameRate,
        rootAnimationLayer: rootAnimationLayer
      )
    } else if
      let imageLayer = self as? ImageLayerModel,
      let assetLibrary,
      let imageAsset = assetLibrary.imageAssets[imageLayer.referenceID]
    {
      ImageCompositionLayer(
        imageLayer: imageLayer,
        size: CGSize(width: imageAsset.width, height: imageAsset.height)
      )
    } else if let textLayer = self as? TextLayerModel {
      TextCompositionLayer(
        textLayer: textLayer,
        textProvider: textProvider,
        fontProvider: fontProvider,
        rootAnimationLayer: rootAnimationLayer
      )
    } else {
      NullCompositionLayer(layer: self)
    }
  }

}
