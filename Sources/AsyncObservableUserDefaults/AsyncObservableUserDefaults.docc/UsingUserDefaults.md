# Using UserDefaults with AsyncObservable

Share one in-memory source for each preference your app owns.

## Overview

### Save a value

Link both products from the AsyncObservable package. The defaults module provides the adapter. Import the main module to use inherited members like `current`, `stream` and `update` with strict member imports.

```swift
import AsyncObservable
import AsyncObservableUserDefaults

let metric = AsyncObservableUserDefaults(key: "usesMetric", initialValue: true)
metric.update { !$0 }
```

The initializer reads JSON-encoded `Data` under the key. If there's no data or it fails to decode, you get the initial value. Pass `saveImmediately: true` to write that value when the key has no `Data`. This can replace a value stored in another format. Existing JSON bytes that fail to decode remain until a later successful save or removal.

Calling `remove()` removes the stored value. The in-memory value stays the same. Unlike the plain observable, this initializer has no buffering option. Each stream is unbounded.

### Change a saved type

The value must be `Codable` and `Sendable`. In an app target that defaults types to the main actor, declare a saved type `nonisolated` so it can encode and decode away from that actor. On compilers before Swift 6.1, omit the `nonisolated` modifier on the struct.

```swift
import AsyncObservable
import AsyncObservableUserDefaults

nonisolated struct Preferences: Codable, Sendable {
  var usesMetric = true
  var fontSize: Int?
}

let settings = AsyncObservableUserDefaults(key: "preferences", initialValue: Preferences())
settings.update { old in
  var next = old
  next.fontSize = 16
  return next
}
```

If older data lacks `fontSize`, this optional property decodes as nil. Adding a required property with an initial value such as `var fontSize = 14` can still make decoding fail. Use an optional or provide an `init(from:)` that handles the missing key.

**Test against JSON from the previous app before editing a real preference.** A decode failure silently falls back to the initial value. The next successful update can replace all the old settings.

### Share a suite

Pass `userDefaults:` to use a different suite. An app group shares storage, but each instance reads it just once. A widget, another process or another instance can change a key without updating this object's `current` or its streams. The next local edit can overwrite those external changes. Coordinate writes if more than one owner needs the key.

### How saves are ordered

Saving is best effort. Encoding and defaults callbacks run outside the state queue. An encoding error leaves the saved value alone and isn't reported to the caller. Keep encoding inexpensive for UI edits.

- A normal update starts and finishes a save before returning if no save is in progress. This doesn't guarantee a disk flush.
- During a save, concurrent or reentrant writers can return after committing in memory. The active writer drains the newest pending save or removal. Intermediate saves may be skipped. Stream delivery is unchanged.
- If you call from the serial queue you supplied, persistence is scheduled asynchronously so observers can read without waiting on that queue.
- Passing `notifyObservers: false` suppresses stream publication and the save for that edit.
