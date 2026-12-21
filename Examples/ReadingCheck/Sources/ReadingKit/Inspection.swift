internal import AsyncEvents
public import AsyncObservable

public struct Counts: Sendable, Equatable {
  public fileprivate(set) var accepted = 0
  public fileprivate(set) var rejected = 0
  public var processed: Int { accepted + rejected }
}

public actor Inspection {
  public enum Problem: Error { case finished, overrun, invalidCapacity }

  /// The latest complete batch, including its accepted and rejected counts.
  @StateFeed(Counts()) public nonisolated var progress: Feed<Counts>

  /// Every accepted reading in millivolts from future batches, including duplicates.
  @Events(overflow: Problem.overrun, invalidCapacity: Problem.invalidCapacity)
  public func readings(capacity: Int = 64) -> AsyncThrowingStream<Int, any Error>

  public init() {}

  public func submit(_ lines: [String]) throws(Problem) -> Counts {
    var next = progress.current
    for line in lines {
      guard let value = Int(line), (0...5_000).contains(value) else {
        next.rejected += 1
        continue
      }
      guard readingsWriter.send(value) else { throw .finished }
      next.accepted += 1
    }
    guard progressWriter.send(next) else { throw .finished }
    return next
  }

  public func finish() -> Counts {
    readingsWriter.finish()
    progressWriter.finish()
    return progress.current
  }
}
