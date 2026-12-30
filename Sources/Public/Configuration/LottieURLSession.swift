// Created by Andy Bartholomew on 12/2/24.
// Copyright © 2024 Airbnb Inc. All rights reserved.

import Foundation

// MARK: - LottieURLSession

/// A protocol that abstracts URL session functionality for loading Lottie animations.
public protocol LottieURLSession: Sendable {
  /// Creates a data task that retrieves the contents of the specified URL.
  ///
  /// - Parameters:
  ///   - url: The URL to retrieve.
  ///   - completionHandler: The completion handler to call when the load request is complete.
  /// - Returns: A `URLSessionDataTask` that can be resumed or cancelled, or `nil` for mock implementations.
  func lottieDataTask(
    with url: URL,
    completionHandler: @escaping @Sendable (Data?, URLResponse?, (any Error)?) -> Void
  ) -> URLSessionDataTask?
}

// MARK: - URLSession + LottieURLSession

extension URLSession: LottieURLSession {
  public func lottieDataTask(
    with url: URL,
    completionHandler: @escaping @Sendable (Data?, URLResponse?, (any Error)?) -> Void
  ) -> URLSessionDataTask? {
    dataTask(with: url, completionHandler: completionHandler)
  }
}

// MARK: - CancellableLottieURLSession

/// Tracks the single request made by an async URL load. The cancellation handler
/// can run concurrently with the session creating its data task.
///
/// The compiler can't verify NSLock protection, and Mutex requires newer OS
/// versions than Lottie supports. Both mutable fields are only accessed under
/// the lock. Calls to the underlying session and task happen outside it.
// swiftlint:disable:next no_unchecked_sendable
final class CancellableLottieURLSession: LottieURLSession, @unchecked Sendable {

  // MARK: Lifecycle

  init(_ session: LottieURLSession) {
    self.session = session
  }

  // MARK: Internal

  func lottieDataTask(
    with url: URL,
    completionHandler: @escaping @Sendable (Data?, URLResponse?, (any Error)?) -> Void
  ) -> URLSessionDataTask? {
    let task = session.lottieDataTask(with: url, completionHandler: completionHandler)
    let shouldCancel = lock.withLock {
      dataTask = task
      return isCancelled
    }

    if shouldCancel {
      task?.cancel()
    }
    return task
  }

  func cancel() {
    let task = lock.withLock {
      isCancelled = true
      return dataTask
    }
    task?.cancel()
  }

  // MARK: Private

  private let session: LottieURLSession
  private let lock = NSLock()
  private var dataTask: URLSessionDataTask?
  private var isCancelled = false

}
