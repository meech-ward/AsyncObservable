# AsyncObservable and AsyncEvents

**Release candidate** · The versioned installation instructions below apply after 2.0.0 ships. To evaluate this branch now, clone it and use the local package.

Share state from an actor. SwiftUI can show it, any task can follow it, and only the owner can change it.

You can't put `@Observable` on an actor. With AsyncObservable the actor publishes a value once, and readers can get it immediately without waiting for the actor. There's no second copy to keep in sync for the UI.

**2.x requires Swift 6.4.** If you use 0.4.1 or 1.x, [check the stream and storage changes](MIGRATION.md) first. For the old API or iOS 17, use [1.x](https://github.com/meech-ward/AsyncObservable/tree/release/1.x). If you use AsyncCoreBluetooth, choose the same major version for both packages.

## Share a value

Keep the `Writer` private. Give everyone else its `Feed`.

~~~swift
import AsyncObservable

actor Thermometer {
  private let writer = Writer<Int?>(nil)
  nonisolated let temperature: Feed<Int?>

  init() { temperature = writer.feed }

  func record(_ celsius: Int) { writer.send(celsius) }
}
~~~

| What you need | What you write |
| --- | --- |
| A snapshot from any actor | `sensor.temperature.current` |
| A live value in a SwiftUI view | `sensor.temperature.tracked` |
| The latest value whenever a task is ready | `for await value in sensor.temperature.latestValues` |

~~~swift
import AsyncObservable
import SwiftUI

struct TemperatureLabel: View {
  let sensor: Thermometer

  var body: some View {
    if let degrees = sensor.temperature.tracked {
      Text("\(degrees) °C")
    } else {
      Text("Waiting for a reading")
    }
  }
}
~~~

The view reads the current temperature on its first render. If your state already lives on the main actor and only views need it, `@Observable` might be all you need.

## Would skipping a value change the result?

The thermometer reports 21, 21, then 22. A display that catches up later can show 22. A recorder needs all three readings, including both 21s.

Use [AsyncObservable](State.md) for the display and [AsyncEvents](Events.md) for the recorder. They're independent products in this package. If you just need the result of a command, return it.

Here's the same actor with a recorder and the optional [Macros trait](#install) enabled. The macros create the private writers. You decide when to send and finish.

~~~swift
import AsyncObservable
import AsyncEvents

actor Thermometer {
  @StateFeed(nil) nonisolated var temperature: Feed<Int?>

  @Events
  func readings(capacity: Int = 64) -> AsyncThrowingStream<Int, any Error>

  func record(_ celsius: Int) {
    temperatureWriter.send(celsius)
    readingsWriter.send(celsius)
  }

  func finish() {
    temperatureWriter.finish()
    readingsWriter.finish()
  }
}
~~~

Try this inside an `async throws` function.

~~~swift
let sensor = Thermometer()
let display = sensor.temperature.latestValues
let recording = await sensor.readings()

await sensor.record(21)
await sensor.record(21)
await sensor.record(22)
await sensor.finish()

for await value in display {
  if let value { print(value) } // 22
}

for try await value in recording {
  print(value) // 21, 21, 22
}
~~~

The display samples state when the loop first asks. The recorder subscribes **during the call** to `readings()`, before any measurements. Each recorder has its own buffer. If more than 64 readings queue up here, the affected reader drains those 64 and then throws `EventDeliveryError.overflow`. Other readers keep going. [Events without macros](Events.md#write-the-body-when-the-subscription-has-a-policy)

## Install

In Xcode, add [AsyncObservable](https://github.com/meech-ward/AsyncObservable.git) from 2.0.0 up to the next major version. Link the products you use. For `@StateFeed` or `@Events`, enable `Macros` in the project's **Package Dependencies** view. If Xcode asks you to enable the compiler plug-in, review [its source](Sources/AsyncObservableMacros/) at the resolved revision first.

In SwiftPM, add the package to `dependencies`. Include `traits: ["Macros"]` only if you want the macros. Specifying traits needs a manifest with Swift tools 6.1 or newer.

~~~swift
.package(
  url: "https://github.com/meech-ward/AsyncObservable.git",
  from: "2.0.0",
  traits: ["Macros"]
)
~~~

Choose the products in your target’s dependencies.

~~~swift
.product(name: "AsyncObservable", package: "AsyncObservable"),
.product(name: "AsyncEvents", package: "AsyncObservable"),
~~~

For a local checkout beside your package, use `.package(path: "../AsyncObservable", traits: ["Macros"])`. SwiftPM combines trait selections across dependencies. Enabling these macros brings a compiler plug-in built with SwiftSyntax 604.x into clients' builds. The plain products have no external runtime dependencies.

## Platforms

Swift 6.4 with iOS 18, macOS 15, tvOS 18, watchOS 11 or visionOS 2. Tests ran on macOS and Linux, including the optional macros. The Apple SDKs linked at those deployment targets. Runtime coverage varies. The library uses Synchronization and provides `tracked` where Observation is available.

[State](State.md) · [Events](Events.md) · [Run the example and tests](CONTRIBUTING.md) · [Changelog](CHANGELOG.md)
