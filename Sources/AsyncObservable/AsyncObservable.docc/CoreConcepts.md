# How updates work

Use one serial queue per observable and keep writes short.

## Overview

### Write concurrently

Updates, stream registration and publication to reader buffers share one serial queue. The default queue is dedicated to this value. If you pass `serialQueue:`, supply a dedicated serial queue. Avoid waiting on another queue or task in a transform or subclass hook. Taking two observables' queues in opposite orders can deadlock.

An `update` transform runs once. It can read `current` and even write to the same observable. A nested write commits first and the transform's return value commits last. A `mutate` closure edits a local copy, so a reentrant read sees the last committed value. Large copy-on-write collections can incur a copy.

### Limit write access

Keep a private observable on the owner. Share a read-only interface with callers.

```swift
import AsyncObservable

actor Inbox {
  private nonisolated let unread = AsyncObservable(0)
  nonisolated var unreadCount: some AsyncObservableReadOnly<Int> { unread }

  func receivedMessage() { unread.update { $0 + 1 } }
  func markedAllRead() { unread.update(0) }
}
```

### Show or edit a value

The main actor reads the latest value intended for display immediately. A worker schedules a refresh on the main queue. A pending refresh cannot write an older value back over a newer edit.

Use the same source's `observableState` throughout its lifetime. Edits through `observableState.value` commit to the source while it's alive. If that state object outlives the source, edits stay local.

### Skip an update for some readers

- `notifyObservers: false` skips stream publication and the defaults save for that write.
- `updateObservable: false` leaves the last value for display unchanged. For example, `update(1)` followed by `update(2, updateObservable: false)` leaves `current` at 2 and `observable` at 1, even on the first UI read. If no display value exists yet, the first UI read uses `current`.

### Choose a buffer

```swift
import AsyncObservable

let everyChange = AsyncObservable(0)
let latestOnly = AsyncObservable(0, bufferingPolicy: .bufferingNewest(1))
```

Each stream starts at registration. There is no earlier history. See <doc:StreamingValues> for the tradeoffs.
