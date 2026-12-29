# ``AsyncObservable``

Share a value from an actor so tasks can follow it and SwiftUI can display it.

## Overview

Keep the writer private and expose its read-only feed.

```swift
import AsyncObservable

actor Thermometer {
  private let writer = Writer<Int?>(nil)
  nonisolated let temperature: Feed<Int?>

  init() { temperature = writer.feed }

  func record(_ celsius: Int) { writer.send(celsius) }
}
```

A task can read `temperature.current` immediately or follow `temperature.latestValues` in a loop. In a SwiftUI view, read `temperature.tracked`. The optional `Macros` trait enables `@StateFeed` to generate the private writer.

A slow reader can skip to the newest value. For a recorder that needs each measurement, use the AsyncEvents product in this package.

## Topics

### Share state

- ``Writer``
- ``Feed``
