import AsyncObservable
import Testing

@Test func eachReaderSamplesAtItsOwnPace() async {
  let writer = Writer(0)
  let values = writer.feed.latestValues
  var fast = values.makeAsyncIterator()
  var slow = values.makeAsyncIterator()

  #expect(await fast.next() == 0)
  writer.send(1)
  #expect(await fast.next() == 1)
  writer.send(1)
  #expect(await fast.next() == 1)
  writer.send(2)
  writer.finish()

  #expect(await fast.next() == 2)
  #expect(await fast.next() == nil)
  // The first pull samples the latest value, even after publication has ended.
  #expect(await slow.next() == 2)
  #expect(await slow.next() == nil)
  let accepted = writer.send(3)
  #expect(!accepted)
  #expect(writer.feed.current == 2)
}

@Test func aClearedValueIsDifferentFromCompletion() async {
  let writer = Writer<Int?>(4)
  var readings = writer.feed.latestValues.makeAsyncIterator()
  #expect(await readings.next() == .some(4))

  writer.send(nil)
  writer.finish()
  #expect(await readings.next() == .some(nil))
  #expect(await readings.next() == nil)
}

@Test func aReadHandleCanOutliveTheOwner() async {
  func transfer() -> Feed<Int> {
    let writer = Writer(0)
    writer.send(10)
    return writer.feed
  }

  let feed = transfer()
  #expect(feed.current == 10)
  var values = [Int]()
  for await value in feed.latestValues { values.append(value) }
  #expect(values == [10])
}

@Test @MainActor func anActorIsolatedClosureCanAdvanceAnExistingIterator() async {
  let writer = Writer(0)
  var iterator = writer.feed.latestValues.makeAsyncIterator()
  #expect(await iterator.next() == 0)
  await withTaskCancellationHandler {
    writer.send(1)
    let next = await iterator.next()
    #expect(next == 1)
  } onCancel: {
  }
}
