# Moving from 0.4.1 or 1.x to 2.0

The 1.0 maintenance release kept the 0.4.1 stream API and JSON defaults format. Follow the same migration for both. If you also use AsyncCoreBluetooth, move both dependencies to 2.x in one change. A SwiftPM requirement starting at 1.0.0 stays below 2.0.

Start with each use of `.stream`. **Would skipping a value change the result?** A gauge can show the latest reading. A recorder needs both readings even if they are equal.

The old stream subscribed when you accessed the property. By default it queued the current value and every update in an unbounded buffer. The new [state feed](State.md#follow-state) samples on the first pull. A separate [event subscription](Events.md) registers during the call and bounds the queue for each reader.

## One producer, two readers

A thermometer used to hold an `AsyncObservableUnwrapped<Int>(nil)`. With the optional [Macros trait](README.md#install), give each reader the data it needs.

~~~swift
import AsyncEvents
import AsyncObservable

actor Thermometer {
  @StateFeed(nil) nonisolated var temperature: Feed<Int?>

  @Events
  func readings(capacity: Int = 64) -> AsyncThrowingStream<Int, any Error>

  func record(_ value: Int) {
    temperatureWriter.send(value)
    readingsWriter.send(value)
  }

  func finish() {
    temperatureWriter.finish()
    readingsWriter.finish()
  }
}
~~~

Register the recorder before the first measurement. In an `async throws` function, delay both loops until the producer finishes.

~~~swift
let sensor = Thermometer()
let display = sensor.temperature.latestValues
let recording = await sensor.readings()

await sensor.record(21)
await sensor.record(21)
await sensor.record(22)
await sensor.finish()

for await reading in display {
  guard let reading else { continue }
  print(reading) // 22
}

for try await reading in recording {
  print(reading) // 21, 21, 22
}
~~~

If you change the recorder’s capacity to two, it delivers both 21s and then throws `EventDeliveryError.overflow`. A fresh subscription only sees future events. Use a persistent log if recovery requires replay. If you need the current value followed by every change, [subscribe with an initial value](Events.md#write-the-body-when-the-subscription-has-a-policy) in one actor turn. Reading `current` and subscribing separately can lose an update in between.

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

Without macros, use the [explicit writer](State.md#publish-state) and [event source](Events.md#write-the-body-when-the-subscription-has-a-policy). Each writer closes when released. Call `finish()` to end delivery earlier. A retained feed still exposes its final snapshot.

## Keep existing preferences

Version 2.0 leaves out `AsyncObservableUserDefaults`. The 0.4.1 and 1.x adapters store JSON as `Data`. Keep the original key, suite and data format. This example uses standard defaults and the original settings type. Only a missing key gets a fresh value.

~~~swift
import AsyncObservable
import Foundation

nonisolated struct Preferences: Codable, Sendable {
  var usesMetric = true
  var fontSize: Int?
}

actor PreferenceStore {
  enum Problem: Error { case unexpectedFormat }

  nonisolated let preferences: Feed<Preferences>
  private let writer: Writer<Preferences>
  private let key: String

  init(key: String = "preferences") throws {
    self.key = key
    let value: Preferences
    if let saved = UserDefaults.standard.object(forKey: key) {
      guard let data = saved as? Data else { throw Problem.unexpectedFormat }
      value = try JSONDecoder().decode(Preferences.self, from: data)
    } else {
      value = Preferences()
    }
    writer = Writer(value)
    preferences = writer.feed
  }

  func update(_ change: @Sendable (inout Preferences) -> Void) throws {
    var next = preferences.current
    change(&next)
    UserDefaults.standard.set(try JSONEncoder().encode(next), forKey: key)
    writer.send(next)
  }
}
~~~

The old adapter silently used the initial value if decoding failed. This initializer throws, leaving the old bytes intact. Handle that error before deciding whether to replace the data. The owner encodes each edit before publishing it. Implement removal explicitly if your app needs it. Test your migration with data saved by the version your users have.

## Upgrade together

Choose 2.0 explicitly. A client using `from: "0.4.1"` remains on 0.x when it updates packages. Check the [toolchain and deployment targets](README.md#platforms). Update any dependency that still requires the old API, including dependencies tracking a branch. A version requirement on one package alone cannot protect you from changes to another package’s branch.
