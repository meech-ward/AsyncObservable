import AsyncObservableUserDefaults
import Foundation
import Testing

@Test("Legacy JSON survives suppressed notifications, UI edits and concurrent increments")
@MainActor @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
func legacyPersistence() throws {
  let name = "legacy-\(UUID().uuidString)"
  let store = try #require(UserDefaults(suiteName: name))
  defer { store.removePersistentDomain(forName: name) }
  store.set(Data("4".utf8), forKey: "count")
  let source = AsyncObservableUserDefaults(key: "count", initialValue: 0, userDefaults: store)
  #expect(source.current == 4)
  source.update(5, notifyObservers: false)
  #expect(store.data(forKey: "count") == Data("4".utf8))
  source.observableState.value = 7
  #expect(store.data(forKey: "count") == Data("7".utf8))
  DispatchQueue.concurrentPerform(iterations: 32) { _ in source.update { $0 + 1 } }
  #expect(source.current == 39)
  #expect(store.data(forKey: "count") == Data("39".utf8))
}
