import Foundation

// Registration, replay and publication stay on the owner's serial queue. Termination
// can happen while a different owner evicts a buffered stream, so it must never
// enter the owner's queue. The lock protects only the dictionary, never a yield.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
final class StreamReaders<Element: Sendable>: @unchecked Sendable {
  private typealias Continuation = AsyncStream<Element>.Continuation
  private let lock = NSLock()
  private var readers: [UUID: Continuation] = [:]

  var count: Int { lock.withLock { readers.count } }

  func register(_ continuation: AsyncStream<Element>.Continuation) {
    let id = UUID()
    continuation.onTermination = { [weak self] _ in
      self?.remove(id)
    }
    lock.withLock { readers[id] = continuation }
  }

  func yield(_ value: Element) {
    let snapshot = lock.withLock { readers }
    for (id, reader) in snapshot {
      if case .terminated = reader.yield(value) { remove(id) }
    }
  }

  private func remove(_ id: UUID) {
    // Dropping a buffer can itself unregister another reader.
    let removed = lock.withLock { readers.removeValue(forKey: id) }
    withExtendedLifetime(removed) {}
  }
}
