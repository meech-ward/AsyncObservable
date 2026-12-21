# AsyncObservable 1.x

**Release candidate** · The versioned installation instructions below apply after 1.0.0 ships. To evaluate this branch now, clone it and use the local package.

Read a current value, follow updates with an async sequence or display the same state in SwiftUI. This line continues the 0.4.1 API and JSON storage format. [Changes since 0.4.1](CHANGELOG.md).

## Install

In Xcode, add [AsyncObservable](https://github.com/meech-ward/AsyncObservable.git) from `1.0.0` up to the next major version. In SwiftPM add `.package(url: "https://github.com/meech-ward/AsyncObservable.git", from: "1.0.0")`. Link the `AsyncObservable` product for state and `AsyncObservableUserDefaults` for persistence. If you also depend on AsyncCoreBluetooth, select 1.x for both packages.

The manifest declares Swift tools 5.9. Observable state uses Observation and requires macOS 14, iOS 17, tvOS 17 or watchOS 10 on those platforms. The tests use Swift Testing. Run `swift test -c release -j 2` in a source checkout with a toolchain that provides it.

The tools version controls how SwiftPM reads the manifest. We validated this release with Apple Swift 6.4. Separate Linux clients exercised both products with Swift 5.9.2 and 6.0.3. The oldest Apple compilers and OS versions remain unverified.

## Read, change and subscribe

```swift
import AsyncObservable

let counter = AsyncObservable(0)
let updates = counter.stream
counter.update(1)
counter.update { $0 + 1 }
counter.mutate { $0 += 1 }

print(counter.current) // 3
for await value in updates.prefix(4) {
  print(value) // 0, 1, 2, 3
}
```

`current` and `raw` are synchronous snapshots. The stream registers when you get the property. Each reader should create its own stream. Equal consecutive writes stay distinct. `AsyncObservable<Int?>` includes resets to nil. `AsyncObservableUnwrapped<Int>` omits those resets from its stream.

Buffering defaults to unbounded. Choose `.bufferingNewest(1)` for a display that can skip intermediate values. A bounded legacy stream can drop values silently. Cancel readers when the owning task ends. Check cancellation before processing buffered values if continuing would cause unwanted work. Releasing the source alone does not guarantee a waiting reader wakes.

## Update a view

```swift
import AsyncObservable
import SwiftUI

@MainActor
struct CounterView: View {
  let counter: AsyncObservable<Int>

  var body: some View {
    Stepper(
      "Count \(counter.observable)",
      value: Binding(
        get: { counter.observable },
        set: { counter.observableState.value = $0 }
      )
    )
  }
}
```

The UI projection reads the latest projected value immediately. A worker schedules invalidation on the main queue. A queued invalidation cannot write older data back into a view. Use the same source's `observableState` throughout its lifetime. The projection can outlive the source, in which case edits stay local.

`updateObservable: false` skips the projection. For example, `update(1)` followed by `update(2, updateObservable: false)` leaves `current` at 2 and `observable` at 1, even on the first UI read. If no value has ever been projected, the first read uses `current`. `notifyObservers: false` suppresses stream callbacks and the defaults save for that write.

## Write concurrently

Transforms run once on the same serial queue as commits, stream registration and delivery to buffers. A transform can inspect `current`. If it explicitly writes the same source, the nested write commits first and the transform's returned value commits last. `mutate` edits a local copy to allow reentrant reads. Large copy-on-write collections can incur a copy.

Use the default queue or supply a dedicated serial one with `serialQueue:`. Keep transforms and subclass callbacks short. Avoid synchronously waiting on work that could require the queue or taking two observables' queues in opposite orders.

## Persist a value

```swift
import AsyncObservableUserDefaults

let count = AsyncObservableUserDefaults(key: "count", initialValue: 0)
count.update { $0 + 1 }
```

The value must be `Sendable` and `Codable`. Initialization reads JSON data under the given key. A missing value uses the supplied initial value. Use `saveImmediately: true` to write that initial value to a missing key. Saving is best effort. `remove()` removes the persistent value and leaves the in-memory value unchanged.

Encoding and defaults callbacks run outside the state queue. A normal update with no save in progress runs the save before returning. During a save, concurrent or reentrant writers return after committing in memory. The active writer then processes the newest pending save or removal. Intermediate saves may be skipped. This leaves stream delivery unchanged. When you call from inside a serial queue you supplied, persistence is scheduled asynchronously so observers can read the value without blocking on that queue. Keep encoding inexpensive, especially for UI edits.
