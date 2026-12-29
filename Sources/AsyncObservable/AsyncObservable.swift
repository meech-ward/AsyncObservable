import Foundation

/// Share a value between tasks and SwiftUI.
///
/// Read `current` for a snapshot, `observable` in a view or `stream` for updates.
/// Each call to `stream` registers an independent reader with its own buffer.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
open class AsyncObservable<T: Sendable>: AsyncObservableBase<T>, AsyncObservableReadOnly, @unchecked Sendable {
  let continuations = StreamReaders<T>()

  override open func updateNotifiers(_ value: T) {
    synchronized { continuations.yield(value) }
  }

  // Register and seed the reader in one operation.
  internal func streamOf() -> StreamOf<T> {
    return StreamOf<T>(
      bufferingPolicy: bufferingPolicy,
      builder: { [weak self] continuation in
        guard let self else { return }
        self.synchronized {
          self.continuations.register(continuation)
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
