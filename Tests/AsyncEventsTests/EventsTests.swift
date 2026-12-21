#if Macros
  import AsyncEvents
  import Testing

  private actor Build {
    enum Problem: Error { case slow, invalid }

    @Events(overflow: Problem.slow, invalidCapacity: Problem.invalid)
    func lines(capacity: Int = 2) -> AsyncThrowingStream<String, any Error>

    @Events
    nonisolated func warnings(capacity: Int = 1) -> AsyncThrowingStream<String, any Error>

    func run() {
      linesWriter.send("compile")
      linesWriter.send("compile")
      warningsWriter.send("deprecated")
      linesWriter.send("link")
      linesWriter.finish()
      warningsWriter.finish()
    }
  }

  @Test("Generated subscriptions preserve duplicate lines and fail only the slow listener")
  func events() async throws {
    let build = Build()
    let log = await build.lines(capacity: 3)
    let alerts = build.warnings()
    var preview = await build.lines().makeAsyncIterator()
    var invalid = await build.lines(capacity: 0).makeAsyncIterator()
    await #expect(throws: Build.Problem.invalid) { try await invalid.next(isolation: #isolation) }
    await build.run()
    var all: [String] = []
    for try await item in log { all.append(item) }
    #expect(all == ["compile", "compile", "link"])
    #expect(try await preview.next(isolation: #isolation) == "compile")
    #expect(try await preview.next(isolation: #isolation) == "compile")
    await #expect(throws: Build.Problem.slow) { try await preview.next(isolation: #isolation) }
    var notices: [String] = []
    for try await item in alerts { notices.append(item) }
    #expect(notices == ["deprecated"])
  }
#endif
