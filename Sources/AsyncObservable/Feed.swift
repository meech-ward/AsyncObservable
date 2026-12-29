import Synchronization

#if canImport(Observation)
  import Observation
#endif

/// Publishes values to a ``Feed``. Keep the writer private and share its `feed`.
///
/// Publish a complete snapshot in one synchronous call. Releasing the writer
/// finishes the feed even when another object still holds the read handle.
public nonisolated struct Writer<Value: Sendable>: ~Copyable {
  /// A shareable handle that has no reference back to this writer.
  public let feed: Feed<Value>

  /// Start with a real value. Use an optional payload if absence is meaningful.
  public init(_ initial: Value) { feed = Feed(initial) }

  /// Publish a snapshot. Returns false if the feed was already finished.
  ///
  /// Every accepted send advances the version, even for equal values.
  /// A reader that falls behind samples the newest available value.
  @discardableResult
  @inlinable public func send(_ value: Value) -> Bool { feed.replace(value) }

  /// Stop accepting updates and wake suspended readers. Calling again is safe.
  /// Send a terminal value first if the domain has one.
  public func finish() { feed.close() }
  deinit { feed.close() }
}

@available(*, unavailable)
extension Writer: Sendable {}

#if canImport(Observation)
  @MainActor @Observable
  private final class Display {
    var revision: UInt64 = 0
  }
#endif

/// A read-only handle to the latest value an owner published.
///
/// Use ``current`` for a one-time read and ``latestValues`` to follow state.
/// In SwiftUI, read `tracked` in the view body.
public nonisolated final class Feed<Value: Sendable>: Sendable {
  @usableFromInline internal enum Refresh: Sendable { case idle, armed, pending }
  @usableFromInline internal typealias Waiters = [UInt64: CheckedContinuation<Void, Never>]
  @usableFromInline internal struct Storage: Sendable {
    @usableFromInline internal var value: Value
    @usableFromInline internal var version: UInt64 = 0
    @usableFromInline internal var closed = false
    @usableFromInline internal var refresh = Refresh.idle
    var nextID: UInt64 = 0
    @usableFromInline internal var waiters: Waiters = [:]
  }

  @usableFromInline internal let storage: Mutex<Storage>
  #if canImport(Observation)
    @MainActor private lazy var display = Display()
  #endif

  fileprivate init(_ initial: Value) { storage = Mutex(Storage(value: initial)) }

  /// Read once from any actor, without tracking changes.
  @inlinable public var current: Value { storage.withLock { $0.value } }

  #if canImport(Observation)
    /// Read the current value for SwiftUI or another Observation scope on the main actor.
    ///
    /// Read once per decision. The owner can publish between two reads.
    /// Several changes can share one view refresh.
    @MainActor public var tracked: Value {
      _ = display.revision
      return storage.withLock {
        if $0.refresh == .idle { $0.refresh = .armed }
        return $0.value
      }
    }
  #endif

  @inlinable internal func replace(_ value: Value) -> Bool {
    var retired = value
    var wake: Waiters?
    var refresh = false
    let accepted = storage.withLock { state in
      guard !state.closed else { return false }
      swap(&state.value, &retired)
      state.version += 1
      if !state.waiters.isEmpty {
        wake = state.waiters
        state.waiters = [:]
      }
      if state.refresh == .armed {
        state.refresh = .pending
        refresh = true
      }
      return true
    }
    // A retired payload can run arbitrary code in its deinitializer.
    withExtendedLifetime(retired) {}
    if let wake { resume(wake) }
    if refresh { invalidate() }
    return accepted
  }

  @usableFromInline internal func resume(_ wake: Waiters) {
    for waiter in wake.values { waiter.resume() }
  }

  @usableFromInline internal func invalidate() {
    #if canImport(Observation)
      Task { @MainActor [weak self] in
        guard let self else { return }
        storage.withLock { $0.refresh = .idle }
        display.revision &+= 1
      }
    #endif
  }

  fileprivate func close() {
    let wake = storage.withLock { state -> Waiters in
      state.closed = true
      let waiters = state.waiters
      state.waiters = [:]
      return waiters
    }
    for waiter in wake.values { waiter.resume() }
  }

  /// Read the current value on the first pull, then the latest. Intermediate values can be skipped.
  ///
  /// Each iterator has its own position. Equal sends can produce equal elements.
  /// An uncancelled reader receives the final version once if it has not seen it yet.
  /// Use a separate event source when every occurrence matters.
  public var latestValues: Values { Values(feed: self) }

  /// An independent view of the feed with no replay buffer.
  public struct Values: AsyncSequence, Sendable {
    fileprivate let feed: Feed

    public func makeAsyncIterator() -> Iterator { Iterator(feed: feed) }

    /// A cursor that releases its feed when iteration ends.
    public struct Iterator: AsyncIteratorProtocol {
      fileprivate var feed: Feed?
      fileprivate var version: UInt64?

      /// Return the newest unseen snapshot, or suspend until the feed changes or ends.
      public mutating func next(isolation actor: isolated (any Actor)? = #isolation) async -> Value? {
        pull: while let feed, !Task.isCancelled {
          switch feed.poll(after: version) {
          case .sample(let number, let value):
            version = number
            return .some(value)
          case .wait(let id, let seen):
            await feed.wait(id: id, after: seen)
          case .end:
            break pull
          }
        }
        feed = nil
        return nil
      }
    }
  }

  private enum Poll {
    case sample(UInt64, Value)
    case wait(UInt64, UInt64)
    case end
  }

  private func poll(after version: UInt64?) -> Poll {
    storage.withLock { state in
      if version != state.version { return .sample(state.version, state.value) }
      guard !state.closed else { return .end }
      state.nextID += 1
      return .wait(state.nextID, state.version)
    }
  }

  // Only suspended pulls register. The second check covers writes, finish and
  // cancellation between discovering that we're caught up and installing a waiter.
  private nonisolated(nonsending) func wait(id: UInt64, after version: UInt64) async {
    await withTaskCancellationHandler {
      await withCheckedContinuation { continuation in
        let installed = storage.withLock { state in
          guard !state.closed, state.version == version, !Task.isCancelled else { return false }
          state.waiters[id] = continuation
          return true
        }
        if !installed { continuation.resume() }
      }
    } onCancel: {
      let waiter = self.storage.withLock { $0.waiters.removeValue(forKey: id) }
      waiter?.resume()
    }
  }
}
