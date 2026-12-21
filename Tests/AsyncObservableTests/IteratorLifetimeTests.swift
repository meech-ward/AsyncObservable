import AsyncObservable
import Testing

@Test @MainActor func copiedCursorsReleaseTheFeedIndependently() async {
  weak var source: Feed<Int>?

  @inline(never) func readers() async -> (Feed<Int>.Values.Iterator, Feed<Int>.Values.Iterator) {
    let writer = Writer(1)
    source = writer.feed
    var first = writer.feed.latestValues.makeAsyncIterator()
    #expect(await first.next() == 1)
    let second = first
    writer.send(2)
    writer.finish()
    #expect(await first.next() == 2)
    #expect(await first.next() == nil)
    return (first, second)
  }

  var (first, second) = await readers()
  #expect(source != nil)
  #expect(await first.next() == nil)
  #expect(await second.next() == 2)
  #expect(await second.next() == nil)
  withExtendedLifetime((first, second)) {
    #expect(source == nil)
  }
}
