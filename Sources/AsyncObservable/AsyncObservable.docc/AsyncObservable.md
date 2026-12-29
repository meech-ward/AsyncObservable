# ``AsyncObservable``

Share state that a SwiftUI view can show and any task can follow.

## Overview

Read `current` once, use `observable` in a view, or follow a separate `stream` in each task. The stream registers as soon as you access it.

```swift
import AsyncObservable

let received = AsyncObservable(0)
let updates = received.stream
received.update { $0 + 512 }

for await count in updates.prefix(2) {
  print(count) // 0, 512
}
```

To keep a value between launches, add the `AsyncObservableUserDefaults` product from this package.

## Topics

### Read and write state

- <doc:GettingStarted>
- <doc:CoreConcepts>
- <doc:StreamingValues>
- <doc:UnwrappedValues>
- <doc:UseCases>
- <doc:UserDefaults>

### Main API

- ``AsyncObservable/AsyncObservable``
- ``AsyncObservableBase``
- ``AsyncObservableReadOnly``
- ``AsyncObservableUnwrapped``
- ``AsyncObservableUnwrappedStreamReadOnly``
- ``StreamOf``
