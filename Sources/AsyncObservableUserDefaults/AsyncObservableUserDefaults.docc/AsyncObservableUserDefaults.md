# ``AsyncObservableUserDefaults``

Keep a preference between launches and follow updates while the app runs.

## Overview

Link both products. The initializer reads JSON from UserDefaults once. Reading `current` returns the in-memory value. Changes made by another writer won't appear automatically.

```swift
import AsyncObservable
import AsyncObservableUserDefaults

let metric = AsyncObservableUserDefaults(key: "usesMetric", initialValue: true)
metric.update(false)
print(metric.current) // false
```

If saved data no longer decodes, the next successful edit can overwrite it. Read <doc:UsingUserDefaults> before changing a saved type.

## Topics

### Setup and storage

- <doc:UsingUserDefaults>
- ``AsyncObservableUserDefaults/AsyncObservableUserDefaults``
