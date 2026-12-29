import Dispatch
import Foundation

/// Read an observable and follow its updates without exposing the owner's write methods.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
public protocol AsyncObservableReadOnly<T>: Sendable {
  /// The type of value being observed.
  associatedtype T: Sendable

  /// Read this in a SwiftUI view body to track changes on the main actor.
  @MainActor
  var observable: T { get }

  /// Register for the current value and published updates, subject to buffering.
  var stream: StreamOf<T> { get }

  /// The original name for `current`.
  var raw: T { get }
  /// A synchronous snapshot of the current value, also available as `raw`.
  var current: T { get }
}

/// Read an optional value and follow non-nil updates without exposing the owner's write methods.
/// A reset to nil affects `current` and `observable` but skips the stream.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
public protocol AsyncObservableUnwrappedStreamReadOnly<T>: Sendable {

  /// The type of value being observed.
  associatedtype T: Sendable

  /// Read this in a SwiftUI view body to track changes on the main actor.
  @MainActor
  var observable: T? { get }

  /// Register for non-nil values only, subject to buffering.
  var stream: StreamOf<T> { get }

  /// The original name for `current`.
  var raw: T? { get }
  /// A synchronous snapshot of the current value, also available as `raw`.
  var current: T? { get }
}
