import AsyncObservable
import Foundation

/// Keep an observable preference as JSON-encoded data in UserDefaults.
///
/// Initialization reads the stored data once. Reading `current` returns the in-memory value.
/// Another writer's changes won't appear automatically and a later save can overwrite them.
/// Each stream is unbounded. Import both AsyncObservable and AsyncObservableUserDefaults.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
public class AsyncObservableUserDefaults<T: Sendable & Codable>: AsyncObservable<T>, @unchecked Sendable {
  /// The UserDefaults instance used for persistence
  public let userDefaults: UserDefaults

  /// The key used to store the value in UserDefaults
  public let key: String

  /// Load a saved value and use the initial value if the key has no data or decoding fails.
  ///
  /// Test old JSON before changing a saved type. The next successful edit can overwrite
  /// undecodable data. Saving is best effort and encoding errors are not reported.
  ///
  /// - Parameters:
  ///   - key: The key for the JSON data.
  ///   - initialValue: The fallback when no saved data can be decoded.
  ///   - userDefaults: The suite to read and write. The default is `.standard`.
  ///   - serialQueue: Use the default or provide a dedicated serial queue.
  ///   - saveImmediately: Write the fallback at creation only when `data(forKey:)` returns nil.
  public init(
    key: String,
    initialValue: T,
    userDefaults: UserDefaults = .standard,
    serialQueue: DispatchQueue = DispatchQueue(label: "AsyncObservable"),
    saveImmediately: Bool = false
  ) {
    var _initialValue = initialValue
    self.userDefaults = userDefaults
    let data = userDefaults.data(forKey: key)
    if let data, let value = try? JSONDecoder().decode(T.self, from: data) {
      _initialValue = value
    }

    self.key = key
    super.init(_initialValue, serialQueue: serialQueue)
    if saveImmediately && data == nil {
      save(initialValue, forKey: key)
    }
  }

  /// Notify streams and request a save. Overlapping saves can skip intermediate values.
  override open func updateNotifiers(_ value: T) {
    super.updateNotifiers(value)
    persist(.save(value))
  }

  /// Removes the stored value from UserDefaults.
  /// This does not affect the current in-memory value.
  public func remove() {
    persist(.remove)
  }

  private enum Write {
    case save(T)
    case remove
  }

  // These two fields belong to the observable's serial state queue.
  private var pending: Write?
  private var saving = false

  private func persist(_ write: Write) {
    let shouldStart = synchronized {
      pending = write
      guard !saving else { return false }
      saving = true
      return true
    }
    guard shouldStart else { return }

    // UserDefaults can synchronously call observers on another queue. Let
    // those observers read or write without waiting for this writer.
    afterCurrentCommit { [self] in
      while let next = nextWrite() {
        switch next {
        case .save(let value): save(value, forKey: key)
        case .remove: userDefaults.removeObject(forKey: key)
        }
      }
    }
  }

  private func nextWrite() -> Write? {
    synchronized {
      defer { pending = nil }
      if pending == nil { saving = false }
      return pending
    }
  }

  /// Saves the given object to UserDefaults using JSON encoding.
  ///
  /// - Parameters:
  ///   - object: The object to save
  ///   - key: The key to store the object under
  private func save(_ object: T, forKey key: String) {
    if let encoded = try? JSONEncoder().encode(object) {
      userDefaults.set(encoded, forKey: key)
    }
  }

  /// Retrieves and decodes an object from UserDefaults.
  ///
  /// - Parameters:
  ///   - type: The type of object to decode
  ///   - key: The key the object was stored under
  /// - Returns: The decoded object, or nil if not found or decoding fails
  private func retrieve(_ type: T.Type, forKey key: String) -> T? {
    guard let data = userDefaults.data(forKey: key) else {
      return nil
    }

    return try? JSONDecoder().decode(type, from: data)
  }
}
