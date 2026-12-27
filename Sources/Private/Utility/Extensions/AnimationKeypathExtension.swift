//
//  KeypathSearchableExtension.swift
//  lottie-swift
//
//  Created by Brandon Withrow on 2/4/19.
//

import QuartzCore

extension KeypathSearchable {

  func animatorNodes(for keyPath: AnimationKeypath, history: KeypathSearchHistory = KeypathSearchHistory()) -> [AnimatorNode]? {
    guard history.shouldSearch(self, for: keyPath) else { return nil }

    // Make sure there is a current key path.
    guard let currentKey = keyPath.currentKey else { return nil }

    // Now try popping the keypath for wildcard / child search
    guard let nextKeypath = keyPath.popKey(keypathName) else {
      // We may be on the final keypath. Check for match.
      if
        let node = self as? AnimatorNode,
        currentKey.equalsKeypath(keypathName)
      {
        // This is the final keypath and matches self. Return.s
        return [node]
      }
      /// Nope. Stop Search
      return nil
    }

    var results = [AnimatorNode]()

    if
      let node = self as? AnimatorNode,
      nextKeypath.currentKey == nil
    {
      // Keypath matched self and was the final keypath.
      results.append(node)
    }

    for childNode in childKeypaths {
      // Check if the child has any nodes matching the next keypath.
      if let foundNodes = childNode.animatorNodes(for: nextKeypath, history: history) {
        results.append(contentsOf: foundNodes)
      }

      // In this case the current key is fuzzy and self matches the next keyname,
      // but a node further down could match it as well. Keep digging!
      if
        keyPath.fuzzyWildcardEnds(at: keypathName),
        let foundNodes = childNode.animatorNodes(for: keyPath, history: history)
      {
        results.append(contentsOf: foundNodes)
      }
    }

    guard results.count > 0 else {
      return nil
    }

    return results
  }

  func nodeProperties(
    for keyPath: AnimationKeypath,
    history: KeypathSearchHistory = KeypathSearchHistory()
  ) -> [AnyNodeProperty]? {
    guard history.shouldSearch(self, for: keyPath) else { return nil }

    guard let nextKeypath = keyPath.popKey(keypathName) else {
      /// Nope. Stop Search
      return nil
    }

    /// Keypath matches in some way. Continue the search.
    var results = [AnyNodeProperty]()

    /// Check if we have a property keypath yet
    if
      let propertyKey = nextKeypath.propertyKey,
      let property = keypathProperties[propertyKey],
      history.isNewProperty(property)
    {
      /// We found a property!
      results.append(property)
    }

    if nextKeypath.nextKeypath != nil {
      /// Now check child keypaths.
      for child in childKeypaths {
        if let childProperties = child.nodeProperties(for: nextKeypath, history: history) {
          results.append(contentsOf: childProperties)
        }
      }
    }

    if keyPath.fuzzyWildcardEnds(at: keypathName) {
      /// The key after the wildcard could also be a property of this node (e.g. "**.Color" in "Color.Color").
      if
        let propertyKey = keyPath.propertyKey,
        let property = keypathProperties[propertyKey],
        history.isNewProperty(property)
      {
        results.append(property)
      }

      /// A node further down could match the key after the wildcard as well. Keep digging!
      for child in childKeypaths {
        if let childProperties = child.nodeProperties(for: keyPath, history: history) {
          results.append(contentsOf: childProperties)
        }
      }
    }

    guard results.count > 0 else {
      return nil
    }

    return results
  }

  func layer(for keyPath: AnimationKeypath, history: KeypathSearchHistory = KeypathSearchHistory()) -> CALayer? {
    guard history.shouldSearch(self, for: keyPath) else { return nil }

    if keyPath.nextKeypath == nil, let layerKey = keyPath.currentKey, layerKey.equalsKeypath(keypathName) {
      /// We found our layer!
      return keypathLayer
    }
    guard let nextKeypath = keyPath.popKey(keypathName) else {
      /// Nope. Stop Search
      return nil
    }

    if nextKeypath.currentKey == nil {
      /// The key after a fuzzy wildcard was the final key, and it matched this layer!
      return keypathLayer
    }

    /// Now check child keypaths.
    for child in childKeypaths {
      if let layer = child.layer(for: nextKeypath, history: history) {
        return layer
      }
    }

    if keyPath.fuzzyWildcardEnds(at: keypathName) {
      /// A layer further down could match the key after the wildcard as well. Keep digging!
      for child in childKeypaths {
        if let layer = child.layer(for: keyPath, history: history) {
          return layer
        }
      }
    }

    return nil
  }

  /// Searches this layer's keypaths to find the keypath for the given layer
  func keypath(for layer: CALayer) -> AnimationKeypath? {
    let allKeypaths = layerKeypaths()
    return allKeypaths[layer]
  }

  /// Computes the list of animation keypaths that descend from this layer
  func allKeypaths(for keyPath: AnimationKeypath? = nil) -> [String] {
    var allKeypaths = [String]()

    let newKeypath: AnimationKeypath =
      if let previousKeypath = keyPath {
        previousKeypath.appendingKey(keypathName)
      } else {
        AnimationKeypath(keys: [keypathName])
      }

    allKeypaths.append(newKeypath.fullPath)

    for key in keypathProperties.keys {
      allKeypaths.append(newKeypath.appendingKey(key).fullPath)
    }

    for child in childKeypaths {
      allKeypaths.append(contentsOf: child.allKeypaths(for: newKeypath))
    }

    return allKeypaths
  }

  /// Computes the list of animation keypaths that descend from this layer
  func layerKeypaths(for keyPath: AnimationKeypath? = nil) -> [CALayer: AnimationKeypath] {
    var allKeypaths = [CALayer: AnimationKeypath]()

    let newKeypath: AnimationKeypath =
      if let previousKeypath = keyPath {
        previousKeypath.appendingKey(keypathName)
      } else {
        AnimationKeypath(keys: [keypathName])
      }

    if let layer = self as? CALayer {
      allKeypaths[layer] = newKeypath
    }

    for child in childKeypaths {
      for (layer, keypath) in child.layerKeypaths(for: newKeypath) {
        allKeypaths[layer] = keypath
      }
    }

    return allKeypaths
  }
}

// MARK: - KeypathSearchHistory

/// The nodes that one keypath search visited and the properties that it found. With several fuzzy wildcards
/// in the keypath, a search can reach the same node in many ways.
final class KeypathSearchHistory {

  // MARK: Internal

  /// Whether the search reaches the node with this keypath for the first time
  func shouldSearch(_ node: KeypathSearchable, for keyPath: AnimationKeypath) -> Bool {
    // A search only removes keys from the start of the keypath, so their count tells which keys are left.
    visits.insert(Visit(node: ObjectIdentifier(node), remainingKeys: keyPath.keys.count)).inserted
  }

  /// Whether the search finds the property for the first time. One node can match with different remaining
  /// keys (e.g. "**.A.**.Color" and "**.Color" in "A.A").
  func isNewProperty(_ property: AnyNodeProperty) -> Bool {
    properties.insert(ObjectIdentifier(property)).inserted
  }

  // MARK: Private

  private struct Visit: Hashable {
    let node: ObjectIdentifier
    let remainingKeys: Int
  }

  private var visits = Set<Visit>()
  private var properties = Set<ObjectIdentifier>()
}

extension AnimationKeypath {
  var currentKey: String? {
    keys.first
  }

  var nextKeypath: String? {
    guard keys.count > 1 else {
      return nil
    }
    return keys[1]
  }

  var propertyKey: String? {
    if nextKeypath == nil {
      /// There are no more keypaths. This is a property key.
      return currentKey
    }
    if keys.count == 2, currentKey?.keyPathType == .fuzzyWildcard {
      /// The next keypath is the last and the current is a fuzzy key.
      return nextKeypath
    }
    return nil
  }

  var fullPath: String {
    keys.joined(separator: ".")
  }

  /// Pops the top keypath from the stack if the keyname matches.
  func popKey(_ keyname: String) -> AnimationKeypath? {
    guard
      let currentKey,
      currentKey.equalsKeypath(keyname),
      keys.count > 1
    else {
      // Current key either doesnt match or we are on the last key.
      return nil
    }

    // Pop the keypath from the stack and return the new stack.
    let newKeys: [String]

    if currentKey.keyPathType == .fuzzyWildcard {
      /// Dont remove if current key is a fuzzy wildcard, and if the next keypath doesnt equal keypathname
      if
        let nextKeypath,
        nextKeypath.equalsKeypath(keyname)
      {
        /// Remove next two keypaths. This keypath breaks the wildcard.
        var oldKeys = keys
        oldKeys.remove(at: 0)
        oldKeys.remove(at: 0)
        newKeys = oldKeys
      } else {
        newKeys = keys
      }
    } else {
      var oldKeys = keys
      oldKeys.remove(at: 0)
      newKeys = oldKeys
    }

    return AnimationKeypath(keys: newKeys)
  }

  /// Whether the current key is a fuzzy wildcard and the key after it matches the keyname.
  /// `popKey` removes both keys in this case, but the wildcard could also match this keyname
  /// and end at a node further down (e.g. "**.Group 1.Color" in "Group 1.Group 1.Color").
  func fuzzyWildcardEnds(at keyname: String) -> Bool {
    guard currentKey?.keyPathType == .fuzzyWildcard, let nextKeypath else {
      return false
    }

    return nextKeypath.equalsKeypath(keyname)
  }

  func appendingKey(_ key: String) -> AnimationKeypath {
    var newKeys = keys
    newKeys.append(key)
    return AnimationKeypath(keys: newKeys)
  }
}

extension String {
  var keyPathType: KeyType {
    switch self {
    case "*":
      .wildcard
    case "**":
      .fuzzyWildcard
    default:
      .specific
    }
  }

  func equalsKeypath(_ keyname: String) -> Bool {
    if keyPathType == .wildcard || keyPathType == .fuzzyWildcard {
      return true
    }
    if self == keyname {
      return true
    }
    if let index = firstIndex(of: "*") {
      // Wildcard search.
      let prefix = String(prefix(upTo: index))
      let suffix = String(suffix(from: self.index(after: index)))

      if keyname.count < prefix.count + suffix.count {
        return false
      }

      if prefix.count > 0 {
        // Match prefix.
        if keyname.count < prefix.count {
          return false
        }
        let testPrefix = String(keyname.prefix(upTo: keyname.index(keyname.startIndex, offsetBy: prefix.count)))
        if testPrefix != prefix {
          // Prefix doesnt match
          return false
        }
      }
      if suffix.count > 0 {
        // Match suffix.
        if keyname.count < suffix.count {
          // Suffix doesnt match
          return false
        }
        let index = keyname.index(keyname.endIndex, offsetBy: -suffix.count)
        let testSuffix = String(keyname.suffix(from: index))
        if testSuffix != suffix {
          return false
        }
      }
      return true
    }
    return false
  }
}

// MARK: - KeyType

enum KeyType {
  case specific
  case wildcard
  case fuzzyWildcard
}
