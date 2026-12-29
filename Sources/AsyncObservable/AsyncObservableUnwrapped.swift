import Foundation

/// Share an optional value and deliver only non-nil values to stream readers.
///
/// A reset to nil still affects `current` and `observable`. If a stream reader
/// needs to see resets, use `AsyncObservable<T?>` instead.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
open class AsyncObservableUnwrapped<T: Sendable>: AsyncObservableBase<T?>, AsyncObservableUnwrappedStreamReadOnly, @unchecked Sendable {

  private var unwrappedContinuations: [UUID: AsyncStream<T>.Continuation] = [:]

  /// Updates all registered continuations with the new value, but only if the value is non-nil.
  /// This method is called internally when the underlying value changes.
  ///
  /// - Parameter value: The new optional value. Continuations are only updated if non-nil.
  override open func updateNotifiers(_ value: T?) {
    if let value {
      synchronized {
        var terminations: [UUID] = []

        for (id, continuation) in self.unwrappedContinuations {
          let result = continuation.yield(value)
          if case .terminated = result {
            terminations.append(id)
          }
        }
        for id in terminations {
          self.unwrappedContinuations.removeValue(forKey: id)
        }
      }
    }
  }

  /// Internal helper to manage stream continuations
  ///
  /// - Parameters:
  ///   - id: The unique identifier for the continuation
  ///   - continuation: The continuation to store or nil to remove an existing one
  private func setContinuation(id: UUID, continuation: AsyncStream<T>.Continuation?) {
    synchronized {
      if let continuation {
        self.unwrappedContinuations[id] = continuation
      }
      else {
        self.unwrappedContinuations.removeValue(forKey: id)
      }
    }
  }

  /// Register a new reader. The initial value and later updates skip nil.
  /// Delivery is subject to the configured buffering policy.
  public func streamOf() -> StreamOf<T> {
    let id = UUID()
    let bufferingPolicy: AsyncStream<T>.Continuation.BufferingPolicy =
      switch self.bufferingPolicy {
      case .unbounded: .unbounded
      case .bufferingNewest(let count): .bufferingNewest(count)
      case .bufferingOldest(let count): .bufferingOldest(count)
      default: .unbounded
      }
    return StreamOf<T>(
      bufferingPolicy: bufferingPolicy,
      builder: { [weak self] continuation in
        guard let self else { return }
        // A stream can be discarded before its first iterator exists.
        continuation.onTermination = { [weak self] _ in
          self?.setContinuation(id: id, continuation: nil)
        }
        self.synchronized {
          self.setContinuation(id: id, continuation: continuation)
          if let raw = self.raw {
            continuation.yield(raw)
          }
        }
      }
    )
  }

  /// A new stream of non-nil values. Use a separate stream for each reader.
  /// A reader won't hear about resets to nil.
  open var stream: StreamOf<T> {
    streamOf()
  }
}
