# Moving from 0.4.1 or 1.x to 2.0

The 1.0 maintenance release kept the 0.4.1 stream API and JSON defaults format. Follow the same migration for both. If you also use AsyncCoreBluetooth, move both dependencies to 2.x in one change. A SwiftPM requirement starting at 1.0.0 stays below 2.0.

Start with each use of `.stream`. **Would skipping a value change the result?** A gauge can show the latest reading. A recorder needs both readings even if they are equal.

The old stream subscribed when you accessed the property. By default it queued the current value and every update in an unbounded buffer. The new [state feed](README.md#follow-state) samples on the first pull. A separate [event subscription](Events.md) registers during the call and bounds the queue for each reader.

## One producer, two readers

A meter used to hold an `AsyncObservableUnwrapped<Int>(nil)`. With the optional [Macros trait](README.md#add-to-a-package), give each reader the data it needs.

~~~swift
import AsyncEvents
import AsyncObservable

actor Meter {
  @StateFeed(nil) nonisolated var latest: Feed<Int?>

  @Events
  func readings(capacity: Int = 64) -> AsyncThrowingStream<Int, any Error>

  func record(_ value: Int) {
    latestWriter.send(value)
    readingsWriter.send(value)
  }

  func finish() {
    latestWriter.finish()
    readingsWriter.finish()
  }
}
~~~

Register the recorder before the first measurement. In an `async throws` function, delay both loops until the producer finishes.

~~~swift
let meter = Meter()
let display = meter.latest.latestValues
let recording = await meter.readings()

await meter.record(72)
await meter.record(72)
await meter.record(75)
await meter.finish()

for await reading in display {
  guard let reading else { continue }
  print(reading) // 75
}

for try await reading in recording {
  print(reading) // 72, 72, 75
}
~~~

If you change the recorder’s capacity to two, it delivers both 72s and then throws `EventDeliveryError.overflow`. A fresh subscription only sees future events. Use a persistent log if recovery requires replay. If you need the current value followed by every change, [subscribe with an initial value](Events.md#write-the-body-when-the-subscription-has-a-policy) in one actor turn. Reading `current` and subscribing separately can lose an update in between.

## Map the remaining calls

| In 0.4.1 | In 2.0 |
| --- | --- |
| `AsyncObservable<T>` and `AsyncObservableReadOnly<T>` | Keep a private `Writer<T>` and share its `Feed<T>`. The macro creates the writer for you. |
| `AsyncObservableUnwrapped<T>` and `AsyncObservableUnwrappedStreamReadOnly<T>` | Share a `Feed<T?>`. A cleared value is a real element. Filter it in the loop if appropriate. |
| `.raw` or `.current` | Read `.current` synchronously on any actor. |
| `.observable` or reading `.observableState.value` | Read `.tracked` on MainActor inside SwiftUI or an Observation scope. It reads the live snapshot. Refreshes can coalesce. |
| Writing `.observableState.value` | Call the owner’s method. Keep editable drafts in the view when appropriate. |
| `.update(value)`, `.update { … }` or `.mutate { … }` | Calculate the next value and call `writer.send(next)` on one serial owner with no suspension in between. |
| `AsyncObservableBase` overrides, queue arguments and selective notification flags | Put validation and publication policy in the owner. Publish a snapshot only when ready. |
| `StreamOf` and `bufferingPolicy` | Choose `.latestValues`, bounded event subscriptions or a native Swift stream with the policy you need. |

Without macros, use the [explicit writer](README.md#publish-state) and [event source](Events.md#write-the-body-when-the-subscription-has-a-policy). Each writer closes when released. Call `finish()` to end delivery earlier. A retained feed still exposes its final snapshot.

## Keep existing preferences

Version 2.0 omits `AsyncObservableUserDefaults`. The 0.4.1 adapter stored JSON-encoded `Data`. To read existing preferences, use the same defaults suite and key, load `data(forKey:)`, then decode the original type with `JSONDecoder`. Decide how to handle invalid data separately from a missing key. Initialize the writer with the loaded value. Have the owner encode updates and remove keys explicitly. Test migration with a stored 0.4.1 value before replacing any data.

## Upgrade together

Choose 2.0 explicitly. A client using `from: "0.4.1"` remains on 0.x when it updates packages. Check the [toolchain and deployment targets](README.md#platforms). Update any dependency that still requires the old API, including dependencies tracking a branch. A version requirement on one package alone cannot protect you from changes to another package’s branch.
