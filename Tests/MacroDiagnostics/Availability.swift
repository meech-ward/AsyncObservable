// Compile once as a normal consumer and once with INVALID_MEMBERS.
import AsyncEvents
import AsyncObservable

@available(macOS 99, *) private func seed() -> Int { 1 }
@available(macOS 99, *) private func problem() -> any Error { EventDeliveryError.overflow }

// The owner protects its generated storage at construction.
@available(macOS 99, *)
private actor FutureOwner {
  @StateFeed(seed()) nonisolated var count: Feed<Int>

  @Events(overflow: problem())
  func samples(capacity: Swift::Int) -> AsyncThrowingStream<Int, any Swift::Error>
}

private actor Owner {
  @available(*, deprecated, message: "Use the new owner")
  @StateFeed(0) nonisolated var count: Feed<Int>

  @Events nonisolated func live(capacity: Int) -> AsyncThrowingStream<Int, any Error>

  #if INVALID_MEMBERS
    // A member annotation alone cannot protect code run by the owner's initializer.
    @available(macOS 99, *)
    @StateFeed(seed()) nonisolated var unsafeCount: Feed<Int>

    @available(macOS 99, *)
    @Events(overflow: problem())
    func samples(capacity: Int) -> AsyncThrowingStream<Int, any Error>

    @available(macOS 99, *)
    @Events(overflow: problem())
    nonisolated func updates(capacity: Int) -> AsyncThrowingStream<Int, any Error>

    @StateFeed(0)
    @available(macOS, introduced: 99.0)
    nonisolated var conditionalCount: Feed<Int>

    #if os(macOS)
      @available(macOS 99, *)
    #endif
    @Events func results(capacity: Int) -> AsyncThrowingStream<Int, any Error>
  #endif
}
