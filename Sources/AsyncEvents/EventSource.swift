import Synchronization

/// Failure of one subscription. Other subscribers can keep receiving events.
public enum EventDeliveryError: Error, Equatable {
  /// Registration failed because the requested capacity was zero or negative.
  case invalidCapacity
  /// This reader filled its buffer. It drains the queued events before receiving this error.
  case overflow
}

/// Keep one private source on a serial owner. Calls to publish and finish must not overlap.
/// Every subscription has a separate bounded buffer. Releasing the source finishes its readers.
public nonisolated struct EventSource<Event: Sendable>: ~Copyable {
  /// Read-only access for a client that needs to register from another executor.
  public let subscriptions: EventSubscriptions<Event>

  /// Create a source with errors suited to the caller's domain.
  ///
  /// - Parameters:
  ///   - overflow: The error a reader receives if the next event cannot fit in its buffer.
  ///   - invalidCapacity: The error a reader receives for a nonpositive capacity.
  public init(
    overflow: any Error = EventDeliveryError.overflow,
    invalidCapacity: any Error = EventDeliveryError.invalidCapacity
  ) {
    subscriptions = EventSubscriptions(overflow: overflow, invalidCapacity: invalidCapacity)
  }

  /// Register now. An optional initial event occupies the first buffer slot.
  public func subscribe(capacity: Int, initial: Event? = nil) -> AsyncThrowingStream<Event, any Error> {
    subscriptions.open(capacity: capacity, initial: initial)
  }

  /// Offer this occurrence to all registered readers. Returns false after the source finishes.
  @discardableResult
  public func send(_ event: Event) -> Bool {
    subscriptions.publish(event)
  }

  /// End this group of readers after upstream loss. Future subscriptions remain possible.
  public func failSubscribers(throwing error: any Error) {
    subscriptions.end(throwing: error, permanently: false)
  }

  /// Permanently close the source. Current readers drain before receiving the supplied error.
  /// Subsequent valid subscriptions end immediately without replaying an error or an event.
  public func finish(throwing error: (any Error)? = nil) {
    subscriptions.end(throwing: error, permanently: true)
  }

  deinit { finish() }
}

@available(*, unavailable)
extension EventSource: Sendable {}

/// Registration can run from any actor. Only the owner can publish or finish.
public nonisolated final class EventSubscriptions<Event: Sendable>: Sendable {
  private typealias Stream = AsyncThrowingStream<Event, any Error>
  private typealias Listeners = [ObjectIdentifier: Stream.Continuation]
  private final class Key: Sendable {}
  private let listeners = Mutex<Listeners?>([:])
  private let overflow: any Error
  private let invalidCapacity: any Error

  fileprivate init(overflow: any Error, invalidCapacity: any Error) {
    self.overflow = overflow
    self.invalidCapacity = invalidCapacity
  }

  /// True after the owner finishes. New valid subscriptions end immediately.
  public var isFinished: Bool { listeners.withLock { $0 == nil } }
  /// True when there are no registered readers.
  public var isEmpty: Bool { listeners.withLock { $0?.isEmpty ?? true } }

  /// Register for future events now. Make a separate subscription for each consumer.
  public func subscribe(capacity: Int) -> AsyncThrowingStream<Event, any Error> {
    open(capacity: capacity, initial: nil)
  }

  fileprivate func open(capacity: Int, initial: Event?) -> AsyncThrowingStream<Event, any Error> {
    guard capacity > 0 else {
      return AsyncThrowingStream { [invalidCapacity] in $0.finish(throwing: invalidCapacity) }
    }
    let (stream, listener) = Stream.makeStream(bufferingPolicy: .bufferingOldest(capacity))
    let key = Key()
    listener.onTermination = { [weak self, key] _ in
      let removed = self?.listeners.withLock { $0?.removeValue(forKey: ObjectIdentifier(key)) }
      withExtendedLifetime(removed) {}
    }
    // Only the serial source can provide an initial event. Keep callbacks outside the mutex.
    if let initial {
      guard !isFinished else {
        listener.finish()
        return stream
      }
      listener.yield(initial)
    }
    let accepted = listeners.withLock {
      guard $0 != nil else { return false }
      $0?[ObjectIdentifier(key)] = listener
      return true
    }
    if !accepted { listener.finish() }
    return stream
  }

  fileprivate func publish(_ event: Event) -> Bool {
    guard let readers = listeners.withLock({ $0 }) else { return false }
    for listener in readers.values {
      switch listener.yield(event) {
      case .enqueued, .terminated: break
      case .dropped: listener.finish(throwing: overflow)
      @unknown default: listener.finish(throwing: overflow)
      }
    }
    return true
  }

  fileprivate func end(throwing error: (any Error)?, permanently: Bool) {
    let active = listeners.withLock { state -> Listeners? in
      guard let old = state else { return nil }
      state = permanently ? nil : [:]
      return old
    }
    guard let active else { return }
    for listener in active.values { listener.finish(throwing: error) }
  }
}
