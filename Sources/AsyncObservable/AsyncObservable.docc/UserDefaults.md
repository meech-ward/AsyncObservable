# Persisting a value

Add the `AsyncObservableUserDefaults` product to keep a preference between launches.

Link and import both `AsyncObservable` and `AsyncObservableUserDefaults`. The defaults adapter reads JSON once when created. If it cannot decode the old data, it uses the initial value. The next successful save can overwrite the old data.

See *Using UserDefaults with AsyncObservable* in the AsyncObservableUserDefaults module for setup, migration and save ordering. See <doc:UseCases> to edit a preference from SwiftUI.
