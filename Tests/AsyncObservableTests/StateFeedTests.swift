#if Macros
  import AsyncObservable
  import Observation
  import Testing

  private actor Latest<Value: Sendable> {
    @StateFeed(nil) nonisolated var last: AsyncObservable.Feed<Value?>
    @StateFeed(0) nonisolated var count: Feed<Int>

    func receive(_ value: Value) {
      lastWriter.send(value)
      countWriter.send(count.current + 1)
    }

    func stop() { lastWriter.finish() }
  }

  @Test("Generated writers are independent and a retained feed outlives its owner")
  func ownerLifetime() async {
    func run() async -> Feed<Int> {
      let owner = Latest<String>()
      let last = owner.last
      #expect(last.current == nil)
      await owner.receive("begin")
      await owner.stop()
      await owner.receive("end")
      #expect(last === owner.last)
      #expect(last.current == "begin")
      return owner.count
    }
    let count = await run()
    var reader = count.latestValues.makeAsyncIterator()
    #expect(await reader.next() == 2)
    #expect(await reader.next() == nil)
  }

  @Observable @MainActor
  private final class Settings {
    @StateFeed(false) @ObservationIgnored nonisolated var muted: Feed<Bool>

    func mute() { mutedWriter.send(true) }
  }

  @Test("A main actor owner can publish to a worker without exposing a writer")
  @MainActor func mainActorOwner() async {
    let settings = Settings()
    let muted = settings.muted
    #expect(!muted.tracked)
    settings.mute()
    let read = await Task.detached { muted.current }.value
    #expect(read && muted.tracked)
  }
#endif
