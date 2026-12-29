# Streaming values

A new stream queues the current value immediately, even if you don't iterate until later.

## Overview

### Register before the first change

Try this inside an async function that imports `AsyncObservable`.

```swift
let counter = AsyncObservable(0)
let updates = counter.stream
counter.update(1)
counter.update(2)

for await count in updates.prefix(3) {
  print(count) // 0, 1, 2
}
```

Get a new stream for each reader. If you read `counter.stream` inside a new task instead, registration waits for that task to run. A fast producer could already have published both changes.

### Set a limit

By default a stream buffers every published update after registration, including repeats. A slow reader can use unbounded memory. For a display, `AsyncObservable(0, bufferingPolicy: .bufferingNewest(1))` keeps only the newest pending value. A full bounded buffer can discard values silently.

### Stop reading

Cancel the task when its owner finishes. Releasing the source alone may leave a waiting reader suspended. A cancelled task can still receive buffered values, so check for cancellation before side effects.

```swift
let readings = counter.stream
let task = Task {
  for await reading in readings {
    guard !Task.isCancelled else { return }
    print(reading)
  }
}
// When the owner finishes
task.cancel()
```

An iterator releases its registration when its last copy goes away. A stream discarded without an iterator also releases its registration and buffered values.
