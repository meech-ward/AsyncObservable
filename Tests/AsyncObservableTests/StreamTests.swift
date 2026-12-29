import Foundation
import Testing

@testable import AsyncObservable

@Suite("AsyncObservable Stream Tests")
struct AsyncObservableStreamTests {

  @Test("Should provide updates via async stream")
  @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func testAsyncStream() async {
    let observable = AsyncObservable(0)

    var receivedValues: [Int] = []
    let stream = observable.stream

    // Now set up a task to capture the next values
    let task = Task {
      var count = 0
      for await value in stream {
        receivedValues.append(value)
        count += 1
        if count >= 3 {
          break
        }
      }
    }

    // Make updates that should be observed
    observable.update(1)
    observable.update(2)

    // Allow time for the stream to process values
    try? await Task.sleep(for: .milliseconds(100))
    task.cancel()

    #expect(receivedValues == [0, 1, 2])
  }

  @Test("Should provide updates via async stream inline")
  @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func testAsyncStreamInline() async {
    let observable = AsyncObservable(0)
    #expect(observable.current == 0)
    #expect(await observable.observable == 0)
    var receivedValues: [Int] = []
    // Now set up a task to capture the next values
    let task = Task {
      var count = 0
      for await value in observable.stream {
        receivedValues.append(value)
        count += 1
        if count >= 3 {
          break
        }
      }
    }

    // Allow time for the stream to process value
    try? await Task.sleep(for: .milliseconds(100))

    // Make updates that should be observed
    observable.update(1)
    observable.update(2)

    // Allow time for the stream to process values
    try? await Task.sleep(for: .milliseconds(100))
    task.cancel()

    #expect(receivedValues == [0, 1, 2])
  }

  @Test("Should handle multiple observers")
  @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func testMultipleObservers() async {
    let observable = AsyncObservable(0)

    // Create two separate streams
    let stream1 = observable.stream
    let stream2 = observable.stream

    var values1: [Int] = []
    var values2: [Int] = []

    // Set up tasks to collect subsequent values from both streams
    let task1 = Task {
      for await value in stream1 {
        values1.append(value)
      }
    }

    let task2 = Task {
      for await value in stream2 {
        values2.append(value)
      }
    }

    // Make an update that both streams should receive
    observable.update(1)

    // Allow time for both streams to process values
    try? await Task.sleep(for: .milliseconds(100))
    task1.cancel()
    task2.cancel()

    // Both streams should receive initial value (0) and the update (1)
    #expect(values1 == [0, 1])
    #expect(values2 == [0, 1])
  }

  @Test("Should respect buffering policy")
  @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func testBufferingPolicy() async {
    // Create observable with buffer size of 2
    let observable = AsyncObservable(0, bufferingPolicy: .bufferingNewest(2))

    // Make multiple updates before starting to observe
    observable.update(1)
    observable.update(2)
    observable.update(3)
    observable.update(4)

    // Now start observing - we should get the current value (4) and possibly some buffered values
    var receivedValues: [Int] = []

    // Create a task with a timeout to avoid hanging
    let task = Task {
      for await value in observable.stream {
        receivedValues.append(value)
        if receivedValues.count >= 3 {
          break
        }
      }
    }

    // Add a timeout to ensure the test doesn't hang if the stream doesn't yield enough values
    try? await Task.sleep(nanoseconds: 100_000_000)
    task.cancel()

    // Should have received some values - at minimum the current value
    #expect(receivedValues.count > 0)
    #expect(receivedValues.contains(4), "Should contain the latest value")
  }

  @Test("Should not update observers when notifyObservers is false")
  @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func testSilentUpdate() async {
    let observable = AsyncObservable(10)
    let stream = observable.stream

    // Update without notifying observers
    observable.update(20, notifyObservers: false)

    // Set up a task that will time out if no value is received
    var receivedValue = false
    let task: Task<(), Never> = Task {
      for await _ in stream.dropFirst() {
        receivedValue = true
        break
      }
    }

    // Give some time for potential values to arrive
    try? await Task.sleep(for: .milliseconds(100))
    task.cancel()

    // No value should have been received
    #expect(receivedValue == false)

    // But the internal value should be updated
    #expect(observable.raw == 20)
    await #expect(observable.observable == 20)
  }

  @Test("Should not hold onto continuation if it doesn't have a reference")
  @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func testNoReferenceToContinuation() async throws {
    let observable = AsyncObservable(10)
    let stream: StreamOf<Int> = observable.stream

    @discardableResult
    func getStream() -> StreamOf<Int> {
      observable.stream
    }

    #expect(observable.continuations.count == 1)

    var stream2: StreamOf<Int> = observable.stream

    #expect(observable.continuations.count == 2)

    for await _ in stream2 {
      break
    }

    #expect(observable.continuations.count == 1)

    for await _ in stream {
      break
    }

    #expect(observable.continuations.count == 0)

    stream2 = getStream()
    withExtendedLifetime(stream2) {
      getStream()
      #expect(observable.continuations.count == 1)
    }
  }

  @Test("Replacing a stored stream does not wait for the source to finish another update")
  @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func discardWhileSourceIsBusy() {
    let queue = DispatchQueue(label: "source")
    let source = AsyncObservable(1, serialQueue: queue)
    let holder = AsyncObservable<StreamOf<Int>?>(source.stream)
    let done = DispatchSemaphore(value: 0)

    // Hold the source busy without depending on the timing of two simultaneous updates.
    queue.suspend()
    defer { queue.resume() }
    DispatchQueue.global().async {
      holder.update(nil, updateObservable: false)
      done.signal()
    }
    #expect(done.wait(timeout: .now() + 5) == .success)
    #expect(source.continuations.count == 0)
  }

  @Test("Discarding an unused stream releases its replay even without another notification")
  @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
  func unusedReplay() {
    final class Payload: Sendable {}
    let source = AsyncObservable(Payload())
    let filtered = AsyncObservableUnwrapped<Payload>(Payload())
    let replayAlive = { [weak value = source.current] in value != nil }
    let filteredReplayAlive = { [weak value = filtered.current] in value != nil }

    _ = source.stream
    _ = filtered.stream
    source.update(Payload(), notifyObservers: false)
    filtered.update(nil)
    withExtendedLifetime((source, filtered)) {
      #expect(!replayAlive())
      #expect(!filteredReplayAlive())
    }
  }
}
