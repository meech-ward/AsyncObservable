import AsyncEvents
import Testing

private enum Failure: Error { case gap, tooSlow, capacity }

@Test("Two recorders see equal events. Only the full one ends with overflow")
func twoRecorders() async throws {
  let readings = EventSource<Int>()
  let full = readings.subscribe(capacity: 2)
  let room = readings.subscribe(capacity: 3)
  for reading in [72, 72, 75] { readings.send(reading) }
  readings.finish()
  var slow = full.makeAsyncIterator()
  #expect(try await slow.next(isolation: #isolation) == 72)
  #expect(try await slow.next(isolation: #isolation) == 72)
  await #expect(throws: EventDeliveryError.overflow) {
    try await slow.next(isolation: #isolation)
  }
  #expect(try await slow.next(isolation: #isolation) == nil)
  var log: [Int] = []
  for try await reading in room { log.append(reading) }
  #expect(log == [72, 72, 75])
}

@Test("A fresh subscription only gets future events. Initial replay consumes a slot")
func replay() async throws {
  let changes = EventSource<Int?>(overflow: Failure.tooSlow, invalidCapacity: Failure.capacity)
  changes.send(1)
  var noRoom = changes.subscribe(capacity: 0).makeAsyncIterator()
  await #expect(throws: Failure.capacity) { try await noRoom.next(isolation: #isolation) }
  #expect(changes.subscriptions.isEmpty)
  var trace = changes.subscribe(capacity: 1, initial: .some(nil)).makeAsyncIterator()
  var future = changes.subscribe(capacity: 1).makeAsyncIterator()
  changes.send(2)
  changes.finish()
  let replay = try await trace.next()
  #expect(replay == .some(nil))
  await #expect(throws: Failure.tooSlow) { try await trace.next(isolation: #isolation) }
  #expect(try await future.next() == .some(2))
  #expect(try await future.next() == nil)
}

@Test("Source loss ends current readers. Recovery accepts new readers until final shutdown")
func recovery() async throws {
  let lines = EventSource<String>()
  var first = lines.subscribe(capacity: 8).makeAsyncIterator()
  var second = lines.subscribe(capacity: 1).makeAsyncIterator()
  lines.send("A")
  lines.failSubscribers(throwing: Failure.gap)
  #expect(try await first.next() == "A")
  #expect(try await second.next() == "A")
  await #expect(throws: Failure.gap) { try await first.next(isolation: #isolation) }
  await #expect(throws: Failure.gap) { try await second.next(isolation: #isolation) }
  var again = lines.subscribe(capacity: 1).makeAsyncIterator()
  lines.send("B")
  lines.finish()
  lines.failSubscribers(throwing: Failure.gap)
  lines.finish(throwing: Failure.gap)
  let sent = lines.send("C")
  #expect(!sent)
  #expect(try await again.next() == "B")
  #expect(try await again.next() == nil)
  var late = lines.subscribe(capacity: 2, initial: "C").makeAsyncIterator()
  #expect(try await late.next() == nil)
}

@Test("Losing the publisher finishes pending readers even when a read handle survives")
func lifetime() async throws {
  let access: EventSubscriptions<Int>
  let stream: AsyncThrowingStream<Int, any Error>
  do {
    let source = EventSource<Int>()
    access = source.subscriptions
    stream = access.subscribe(capacity: 1)
    source.send(4)
  }
  #expect(access.isFinished)
  var received: [Int] = []
  for try await value in stream { received.append(value) }
  #expect(received == [4])
  var late = access.subscribe(capacity: 1).makeAsyncIterator()
  #expect(try await late.next() == nil)
}

@Test("Cancellation detaches one empty listener. A sibling still sees the next event")
func cancellation() async throws {
  let source = EventSource<Int>()
  let stream = source.subscribe(capacity: 2)
  let pending = Task {
    var cursor = stream.makeAsyncIterator()
    return try await cursor.next()
  }
  pending.cancel()
  let stopped = try await pending.value
  #expect(stopped == nil)
  #expect(source.subscriptions.isEmpty)
  let sibling = source.subscribe(capacity: 1)
  let another = source.subscribe(capacity: 1)
  let subscriber = Task {
    for try await _ in another {}
  }
  subscriber.cancel()
  try await subscriber.value
  source.send(42)
  source.finish()
  var events: [Int] = []
  for try await event in sibling { events.append(event) }
  #expect(events == [42])
}
