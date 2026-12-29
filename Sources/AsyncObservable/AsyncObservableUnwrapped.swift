import Foundation

/// Share an optional value and deliver only non-nil values to stream readers.
///
/// A reset to nil still affects `current` and `observable`. If a stream reader
/// needs to see resets, use `AsyncObservable<T?>` instead.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
open class AsyncObservableUnwrapped<T: Sendable>: AsyncObservableBase<T?>, AsyncObservableUnwrappedStreamReadOnly, @unchecked Sendable {

  private let continuations = StreamReaders<T>()

  override open func updateNotifiers(_ value: T?) {
    guard let value else { return }
    synchronized { continuations.yield(value) }
  }

  /// Register a new reader. The initial value and later updates skip nil.
  /// Delivery is subject to the configured buffering policy.
  public func streamOf() -> StreamOf<T> {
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
        self.synchronized {
          self.continuations.register(continuation)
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
