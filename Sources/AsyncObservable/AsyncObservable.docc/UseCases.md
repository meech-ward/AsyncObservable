# SwiftUI examples

Read a value in the view body and keep ownership of the work in the app.

## Overview

### Show progress

A view can read the latest count directly even if the import started before the view appeared.

```swift
import AsyncObservable
import SwiftUI

actor PhotoImporter {
  private nonisolated let count = AsyncObservable(0)
  nonisolated var imported: some AsyncObservableReadOnly<Int> { count }

  func copiedPhoto() { count.update { $0 + 1 } }
}

@MainActor
struct ImportLabel: View {
  let importer: PhotoImporter

  var body: some View {
    Text("\(importer.imported.observable) photos imported")
  }
}
```

Return a command's result to its caller. Publish the progress other readers need while it runs.

### Edit a saved preference

Pass one shared source into the view. A local `@Bindable` gives the toggle a binding to the value.

```swift
import AsyncObservable
import AsyncObservableUserDefaults
import SwiftUI

@MainActor
struct UnitsToggle: View {
  let metric: AsyncObservableUserDefaults<Bool>

  var body: some View {
    @Bindable var saved = metric.observableState
    Toggle("Use metric units", isOn: $saved.value)
  }
}
```

For an example that handles sign-out, see <doc:UnwrappedValues>. To persist a setting, see <doc:UserDefaults>.
