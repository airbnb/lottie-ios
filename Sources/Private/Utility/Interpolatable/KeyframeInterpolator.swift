//
//  KeyframeInterpolator.swift
//  lottie-swift
//
//  Created by Brandon Withrow on 1/15/19.
//

import CoreGraphics
import Foundation

// MARK: - KeyframeInterpolator

/// A value provider that produces a value at Time from a group of keyframes
final class KeyframeInterpolator<ValueType: AnyInterpolatable>: ValueProvider {

  // MARK: Lifecycle

  init(keyframes: ContiguousArray<Keyframe<ValueType>>) {
    self.keyframes = keyframes
    if keyframes.count == 1 {
      // A single keyframe is always the leading keyframe.
      leadingKeyframe = keyframes.first
      trailingIndex = keyframes.endIndex
    } else {
      trailingKeyframe = keyframes.first
    }
  }

  // MARK: Internal

  let keyframes: ContiguousArray<Keyframe<ValueType>>

  var valueType: Any.Type {
    ValueType.self
  }

  var storage: ValueProviderStorage<ValueType> {
    .closure { [self] frame in
      // First set the keyframe span for the frame.
      updateSpanIndices(frame: frame)
      lastUpdatedFrame = frame
      // If only one keyframe return its value
      let progress: CGFloat
      let value: ValueType

      if
        let leading = leadingKeyframe,
        let trailing = trailingKeyframe
      {
        /// We have leading and trailing keyframe.
        progress = leading.interpolatedProgress(trailing, keyTime: frame)
        value = leading.interpolate(to: trailing, progress: progress)
      } else if let leading = leadingKeyframe {
        progress = 0
        value = leading.value
      } else if let trailing = trailingKeyframe {
        progress = 1
        value = trailing.value
      } else {
        /// Satisfy the compiler.
        progress = 0
        value = keyframes[0].value
      }
      return value
    }
  }

  /// Returns true to trigger a frame update for this interpolator.
  ///
  /// An interpolator will be asked if it needs to update every frame.
  /// If the interpolator needs updating it will be asked to compute its value for
  /// the given frame.
  ///
  /// Cases a keyframe should not be updated:
  /// - If time is in span and leading keyframe is hold
  /// - If time is after the last keyframe.
  /// - If time is before the first keyframe
  ///
  /// Cases for updating a keyframe:
  /// - If time is in the span, and is not a hold
  /// - If time is outside of the span, and there are more keyframes
  /// - If a value delegate is set
  /// - If leading and trailing are both nil.
  func hasUpdate(frame: CGFloat) -> Bool {
    if lastUpdatedFrame == nil {
      return true
    }

    if
      let leading = leadingKeyframe,
      trailingKeyframe == nil,
      leading.time < frame
    {
      /// Frame is after bounds of keyframes
      return false
    }
    if
      let trailing = trailingKeyframe,
      leadingKeyframe == nil,
      frame < trailing.time
    {
      /// Frame is before bounds of keyframes
      return false
    }
    if
      let leading = leadingKeyframe,
      let trailing = trailingKeyframe,
      leading.isHold,
      leading.time < frame,
      frame < trailing.time
    {
      return false
    }
    return true
  }

  // MARK: Private

  private var lastUpdatedFrame: CGFloat?

  /// The first keyframe strictly after the requested frame, or endIndex.
  /// The preceding keyframe (if any) is the last one at or before the frame.
  private var trailingIndex = 0

  private var leadingKeyframe: Keyframe<ValueType>?
  private var trailingKeyframe: Keyframe<ValueType>?

  private func updateSpanIndices(frame: CGFloat) {
    guard keyframes.count > 1 else { return }

    // Stay in the current span or step to an adjacent one in constant time
    // during ordinary playback in either direction.
    var index = trailingIndex
    if let trailingKeyframe, trailingKeyframe.time <= frame {
      index += 1
      if index < keyframes.endIndex, keyframes[index].time <= frame {
        index = firstKeyframeIndex(after: frame, in: (index + 1)..<keyframes.endIndex)
      }
    } else if let leadingKeyframe, frame < leadingKeyframe.time {
      index -= 1
      if index > 0, frame < keyframes[index - 1].time {
        index = firstKeyframeIndex(after: frame, in: 0..<(index - 1))
      }
    } else {
      return
    }

    trailingIndex = index
    leadingKeyframe = index > 0 ? keyframes[index - 1] : nil
    trailingKeyframe = index < keyframes.endIndex ? keyframes[index] : nil
  }

  /// When scrubbing across multiple spans, binary search the remaining range.
  private func firstKeyframeIndex(after frame: CGFloat, in range: Range<Int>) -> Int {
    var lower = range.lowerBound
    var upper = range.upperBound
    while lower < upper {
      let middle = lower + (upper - lower) / 2
      if keyframes[middle].time <= frame {
        lower = middle + 1
      } else {
        upper = middle
      }
    }
    return lower
  }

}
