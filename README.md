# AsyncObservable 1.x

**Release candidate** · The versioned installation instructions below apply after 1.0.0 ships. To evaluate this branch now, clone it and use the local package.

Share state from an actor. A SwiftUI view can read it immediately and a task can follow the same updates in a loop.

**Already using 0.4.1?** Version 1.x keeps your API and saved JSON format. [See what changed](CHANGELOG.md). For a new project on Swift 6.4, consider [2.x](https://github.com/meech-ward/AsyncObservable/tree/release/2.x). It separates state from events and leaves persistence to your app. If you also use AsyncCoreBluetooth, keep both packages on the same major version.

## Show progress from an actor

A download knows how many bytes have arrived. Its UI needs to show that number without waiting for the actor. Keep the writable observable private and expose a read-only property.

```swift
import AsyncObservable

actor Download {
  private nonisolated let bytes = AsyncObservable(0)
  nonisolated var received: some AsyncObservableReadOnly<Int> { bytes }

  func receivedChunk(size: Int) {
    bytes.update { $0 + size }
  }
}
```

In SwiftUI, read `observable` directly in the view body.

```swift
import AsyncObservable
import SwiftUI

@MainActor
struct DownloadLabel: View {
  let download: Download

  var body: some View {
    Text("\(download.received.observable) bytes received")
  }
}
```

Use `current` to read once from any actor. To follow updates, get a separate stream for each task. Try this inside an async function.

```swift
let download = Download()
let updates = download.received.stream

await download.receivedChunk(size: 512)
await download.receivedChunk(size: 256)
print(download.received.current) // 768

for await count in updates.prefix(3) {
  print(count) // 0, 512, 768
}
```

The stream registered **when you read the property**, before either chunk arrived. By default each reader queues the current value and every published update, including repeats.

- A slow reader's queue can grow indefinitely. If skipping updates is fine, pass `bufferingPolicy: .bufferingNewest(1)` to `AsyncObservable`. Bounded streams can drop values silently.
- Cancel the reading task when you're done. Releasing the observable alone may leave a reader waiting. Check cancellation before side effects if buffered values could still arrive.
- Use `AsyncObservable<Int?>` when clearing a value matters. `AsyncObservableUnwrapped<Int>` skips `nil` in its stream. Both expose the current optional value.

## Write concurrently

Use the default queue or supply a dedicated serial one. Keep transforms short. An `update` closure reads and replaces the value in one turn. Reading `current` and then calling `update` separately can lose another writer's change. [Write order and notification options](Sources/AsyncObservable/AsyncObservable.docc/CoreConcepts.md#write-concurrently)

## Save a preference

Link both products and import both modules. The defaults product supplies persistence and the main module supplies `update`, `current` and `stream`.

```swift
import AsyncObservable
import AsyncObservableUserDefaults

let metric = AsyncObservableUserDefaults(key: "usesMetric", initialValue: true)
metric.update(false)
```

The initializer reads JSON from UserDefaults **once**. Missing data or JSON that no longer decodes gives you the initial value. The next successful save can overwrite the old bytes or a change made by another writer. Check your migration before shipping a change to a saved type.

[Custom Codable types, saving and removal](Sources/AsyncObservableUserDefaults/AsyncObservableUserDefaults.docc/UsingUserDefaults.md) · [Editing a preference in SwiftUI](Sources/AsyncObservable/AsyncObservable.docc/UseCases.md#edit-a-saved-preference)

## Install

In Xcode, add [AsyncObservable](https://github.com/meech-ward/AsyncObservable.git) from 1.0.0 up to the next major version. In your SwiftPM manifest, add this package dependency.

```swift
.package(url: "https://github.com/meech-ward/AsyncObservable.git", from: "1.0.0")
```

In the target’s dependencies, include the second product only if you use persistence.

```swift
.product(name: "AsyncObservable", package: "AsyncObservable"),
.product(name: "AsyncObservableUserDefaults", package: "AsyncObservable"),
```

The manifest uses Swift tools 5.9. Observation requires iOS 17, macOS 14, tvOS 17 or watchOS 10 on those platforms. [Compiler checks and test instructions](CONTRIBUTING.md)

## More examples

- [Replacing, transforming and mutating a value](Sources/AsyncObservable/AsyncObservable.docc/GettingStarted.md)
- [Streaming and cancellation](Sources/AsyncObservable/AsyncObservable.docc/StreamingValues.md)
- [Working with optional values](Sources/AsyncObservable/AsyncObservable.docc/UnwrappedValues.md)
