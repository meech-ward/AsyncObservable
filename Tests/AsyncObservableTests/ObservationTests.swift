#if canImport(Observation)
  import AsyncObservable
  import Observation
  import Synchronization
  import Testing

  @Test(.timeLimit(.minutes(1)))
  @MainActor func onlyTrackedRegistersForUpdates() async {
    let writer = Writer(25)
    let progress = writer.feed
    let changes = AsyncStream<Void>.makeStream()
    defer { changes.continuation.finish() }
    let unexpected = Mutex(false)

    let snapshot = withObservationTracking {
      progress.current
    } onChange: {
      unexpected.withLock { $0 = true }
    }
    let rendered = withObservationTracking {
      progress.tracked
    } onChange: {
      changes.continuation.yield()
    }
    #expect(rendered == 25)
    #expect(snapshot == 25)

    writer.send(50)
    writer.send(75)
    #expect(progress.tracked == 75)
    var iterator = changes.stream.makeAsyncIterator()
    #expect(await iterator.next() != nil)
    #expect(!unexpected.withLock { $0 })
  }
#endif
