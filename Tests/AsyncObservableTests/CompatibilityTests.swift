import AsyncObservable
import Foundation
import Observation
import Testing

@Suite("Legacy write and observation contract", .timeLimit(.minutes(1)))
struct CompatibilityTests {
  @MainActor
  private func drainMainQueue() async {
    await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
  }

  @Test("Queued invalidation cannot replace a newer edit or retain the source")
  @MainActor @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func newerEdit() async {
    var source: AsyncObservable<Int>? = AsyncObservable(0)
    let alive = { [weak source] in source != nil }
    let state = source!.observableState
    source!.update(1)
    #expect(state.value == 1)
    state.value = 2
    await drainMainQueue()
    #expect(source?.current == 2)
    #expect(state.value == 2)
    source = nil
    #expect(!alive())
    state.value = 3
    #expect(state.value == 3)
  }

  @Test("A worker invalidates a registered reader on the main actor")
  @MainActor @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func trackedRead() async {
    let source = AsyncObservable<Int?>(3)
    await confirmation("Read invalidated once") { changed in
      let first = withObservationTracking {
        source.observable
      } onChange: {
        dispatchPrecondition(condition: .onQueue(.main))
        changed()
      }
      #expect(first == 3)
      await Task.detached { source.update(nil) }.value
      await drainMainQueue()
      #expect(source.observable == nil)
      source.update(4, updateObservable: false)
      #expect(source.current == 4)
      #expect(source.observable == nil)
    }
  }

  @Test("Every concurrent increment commits once and reaches the stream in order")
  @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func increments() async {
    let source = AsyncObservable(0)
    let stream = source.stream
    DispatchQueue.concurrentPerform(iterations: 512) { i in
      if i.isMultiple(of: 2) {
        source.update { $0 + 1 }
      }
      else {
        source.mutate { $0 += 1 }
      }
    }
    #expect(source.current == 512)
    var received = [Int]()
    for await value in stream.prefix(513) { received.append(value) }
    #expect(received.count == 513)
    #expect(received.elementsEqual(0...512))
  }

  @Test("A transform can read its source, register a reader and perform a nested write")
  @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func reentry() async {
    let queue = DispatchQueue(label: "CompatibilityTests.write")
    let source = AsyncObservable(11, serialQueue: queue)
    var stream: StreamOf<Int>?
    queue.sync {
      source.update { value in
        stream = source.stream
        source.update(12)
        return value + source.current
      }
      source.mutate { value in
        value += source.current
      }
    }
    var received = [Int]()
    for await value in stream!.prefix(4) { received.append(value) }
    #expect(received == [11, 12, 23, 46])
    #expect(source.current == 46)
  }

  @Test("Subscriptions start at registration, preserve repeats and honor buffering")
  @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func buffering() async {
    let full = AsyncObservable<Int?>(1)
    let filtered = AsyncObservableUnwrapped<Int>(1)
    let newest = AsyncObservable<Int?>(1, bufferingPolicy: .bufferingNewest(1))
    let oldest = AsyncObservable<Int?>(1, bufferingPolicy: .bufferingOldest(1))
    let all = full.stream
    let valid = filtered.streamOf()
    var last = newest.stream.makeAsyncIterator()
    var first = oldest.stream.makeAsyncIterator()
    for value in [nil, 1, 2] {
      full.update(value)
      filtered.update(value)
      newest.update(value)
      oldest.update(value)
    }
    var original = [Int?]()
    var present = [Int]()
    for await value in all.prefix(4) { original.append(value) }
    for await value in valid.prefix(3) { present.append(value) }
    #expect(original == [1, nil, 1, 2])
    #expect(present == [1, 1, 2])
    let latest = await last.next()
    let earliest = await first.next()
    #expect(latest == .some(.some(2)))
    #expect(earliest == .some(.some(1)))
  }
}
