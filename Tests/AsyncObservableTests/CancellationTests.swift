import Testing

@testable import AsyncObservable

@Test(.timeLimit(.minutes(1)))
func cancellingASuspendedReaderLeavesTheOtherReaderWaiting() async throws {
  let writer = Writer("old")
  let feed = writer.feed
  func nextChange() async -> String? {
    var reader = feed.latestValues.makeAsyncIterator()
    _ = await reader.next()
    return await reader.next()
  }

  let cancelled = Task { await nextChange() }
  let remaining = Task { await nextChange() }
  defer {
    cancelled.cancel()
    remaining.cancel()
  }
  // Ensure both pulls are installed before cancelling. No wall-clock assumptions.
  while feed.storage.withLock({ $0.waiters.count }) != 2 {
    try Task.checkCancellation()
    await Task.yield()
  }
  cancelled.cancel()
  #expect(await cancelled.value == nil)
  #expect(feed.storage.withLock { $0.waiters.count } == 1)

  writer.send("new")
  #expect(await remaining.value == "new")
}
