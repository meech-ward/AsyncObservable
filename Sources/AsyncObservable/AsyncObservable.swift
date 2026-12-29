import Foundation

/// Share a value between tasks and SwiftUI.
///
/// Read `current` for a snapshot, `observable` in a view or `stream` for updates.
/// Each call to `stream` registers an independent reader with its own buffer.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
open class AsyncObservable<T: Sendable>: AsyncObservableBase<T>, AsyncObservableReadOnly, @unchecked Sendable {
  internal var continuations: [UUID: AsyncStream<T>.Continuation] = [:]

  /// Updates all registered continuations with the new value.
  /// This method is called internally when the underlying value changes.
  ///
  /// - Parameter value: The new value to send to all observers
  override open func updateNotifiers(_ value: T) {
    synchronized {
      var terminations: [UUID] = []
      for (id, continuation) in self.continuations {
        let result = continuation.yield(value)
        if case .terminated = result {
          terminations.append(id)
        }
      }
      for id in terminations {
        self.continuations.removeValue(forKey: id)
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
        self.continuations[id] = continuation
      }
      else {
        self.continuations.removeValue(forKey: id)
      }
    }
  }

  // Register and seed the reader in one operation.
  internal func streamOf() -> StreamOf<T> {
    let id = UUID()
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
          continuation.yield(self.raw)
        }
      }
    )
  }

  /// Register a reader now. Queue the current value and then published updates, including repeats.
  ///
  /// The default buffer is unbounded. A limited buffer can drop values silently.
  /// Make a fresh stream for each reader and cancel the task when done.
  open var stream: StreamOf<T> {
    streamOf()
  }
}
