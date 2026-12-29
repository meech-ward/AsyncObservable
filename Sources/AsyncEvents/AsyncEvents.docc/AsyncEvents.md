# ``AsyncEvents``

Give each listener its own bounded stream of events, including repeated values.

## Overview

```swift
import AsyncEvents

actor Thermometer {
  private let writer = EventSource<Int>()

  func readings() -> AsyncThrowingStream<Int, any Error> {
    writer.subscribe(capacity: 64)
  }

  func record(_ celsius: Int) { writer.send(celsius) }
}
```

Call `readings()` before the first sample you want to record. Each call creates an independent subscription to future readings. A reader that falls too far behind drains its buffer, then gets an overflow error. Other readers continue. The optional `Macros` trait enables `@Events` to generate a subscription method and private writer.

If you only need the latest value, see the AsyncObservable product in this package.

## Topics

### Send events

- ``EventSource``

### Listen

- ``EventSubscriptions``
- ``EventDeliveryError``
