import AsyncObservableUserDefaults
import Dispatch
import Foundation
import Testing

// Model the cross-queue call made by a synchronous UserDefaults observer.
// Bound the wait so holding the state queue during set() fails without hanging CI.
private final class ObservedDefaults: UserDefaults {
  var onFirstWrite: (@Sendable () -> Void)?

  override func set(_ value: Any?, forKey key: String) {
    super.set(value, forKey: key)
    guard let callback = onFirstWrite else { return }
    onFirstWrite = nil
    let finished = DispatchSemaphore(value: 0)
    DispatchQueue.global().async {
      callback()
      finished.signal()
    }
    #expect(finished.wait(timeout: .now() + 5) == .success)
  }
}

@Test("A defaults observer on another queue can read and replace the pending save")
@available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
func readDuringSave() throws {
  let name = "observer-\(UUID().uuidString)"
  let store = try #require(ObservedDefaults(suiteName: name))
  defer { store.removePersistentDomain(forName: name) }
  let source = AsyncObservableUserDefaults(key: "count", initialValue: 0, userDefaults: store)
  store.onFirstWrite = {
    #expect(source.current == 1)
    source.update(2)
    source.remove()
    source.update(3)
    source.update(4, notifyObservers: false)
  }
  source.update { $0 + 1 }
  #expect(source.current == 4)
  #expect(store.data(forKey: "count") == Data("3".utf8))

  store.onFirstWrite = {
    source.update(6)
    source.remove()
  }
  source.update(5)
  #expect(source.current == 6)
  #expect(store.data(forKey: "count") == nil)
}

@Test("A projection remembers the last eligible update even before its first read")
@MainActor @available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
func projectionBeforeFirstRead() throws {
  let name = "projection-\(UUID().uuidString)"
  let store = try #require(UserDefaults(suiteName: name))
  defer { store.removePersistentDomain(forName: name) }
  let source = AsyncObservableUserDefaults(key: "count", initialValue: 0, userDefaults: store)
  source.update(1)
  source.update(2, updateObservable: false)
  #expect(source.current == 2)
  #expect(source.observable == 1)
  #expect(store.data(forKey: "count") == Data("2".utf8))
}
