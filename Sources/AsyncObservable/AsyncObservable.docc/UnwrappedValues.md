# Working with optional values

Does a reader need to know when the value disappears?

## Overview

### Include a reset

Use an optional payload when clearing the value matters. A reader of account state needs to hear about sign-out. Inside an async function that imports `AsyncObservable`, try the following.

```swift
let account = AsyncObservable<String?>(nil)
let sessions = account.stream
account.update("Ana")
account.update(nil)

for await name in sessions.prefix(3) {
  print(name ?? "Signed out") // Signed out, Ana, Signed out
}
```

### Ignore a reset

Use ``AsyncObservableUnwrapped`` when only the next non-nil value matters. The stream skips nil, including an initial nil. Both `current` and `observable` still show the reset.

```swift
let scanner = AsyncObservableUnwrapped<String>(nil)
let codes = scanner.stream
scanner.update("B42")
scanner.update(nil)

for await code in codes.prefix(1) {
  print(code) // B42
}
print(scanner.current == nil) // true
```
