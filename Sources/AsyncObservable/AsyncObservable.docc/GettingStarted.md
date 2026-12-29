# Getting started with AsyncObservable

Create a value, edit it and follow updates as they arrive.

## Overview

### Install

In Xcode, add the AsyncObservable package from 1.0.0 up to the next major version. In SwiftPM, add the package to your dependencies.

```swift
.package(url: "https://github.com/meech-ward/AsyncObservable.git", from: "1.0.0")
```

Link the product in your target.

```swift
.product(name: "AsyncObservable", package: "AsyncObservable")
```

### Replace, transform or mutate

```swift
import AsyncObservable

let queue = AsyncObservable(["one"])
queue.update(["two"])
queue.update { $0 + ["three"] }
queue.mutate { $0.append("four") }
print(queue.current) // ["two", "three", "four"]
```

Use a direct update to replace the whole value. When the next value depends on the last one, use the closure form of `update` or `mutate`. A separate read followed by a write lets another writer slip in between.

### Choose a reader

- `current` returns a synchronous snapshot. `raw` is another name for it.
- `observable` participates in Observation on the main actor. See <doc:UseCases>.
- `stream` registers a new reader with its own buffer. See <doc:StreamingValues>.
