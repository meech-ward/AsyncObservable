import Dispatch
import Foundation
import Observation

/// A synchronously readable value with stream and main-actor observation support.
/// Use a dedicated serial queue and keep transforms and subclass hooks short.
/// A transform can read this observable. Its return value commits last if it
/// explicitly performs a nested write. Avoid waiting for another queue or task.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, watchOS 10.0, *)
open class AsyncObservableBase<T: Sendable>: @unchecked Sendable {
  // The state object can outlive its owner. Retain only the storage it needs.
  fileprivate final class Storage {
    private let queue: DispatchQueue
    private let key = DispatchSpecificKey<Bool>()
    private var committing = false
    private var afterCommit: (@Sendable () -> Void)?
    var current: T
    // An outer nil means the lazy UI projection has never been initialized.
    var displayed: T?
    weak var state: State?

    init(_ initial: T, queue: DispatchQueue) {
      current = initial
      self.queue = queue
      queue.setSpecific(key: key, value: true)
    }

    deinit {
      queue.setSpecific(key: key, value: nil)
    }

    // Nested transforms and UI edits share the outermost commit. Run a
    // scheduled persistence drain only after giving up the state queue.
    func commit(_ body: () -> Void) {
      if DispatchQueue.getSpecific(key: key) == true {
        body()
        return
      }
      let work = queue.sync {
        committing = true
        body()
        committing = false
        defer { afterCommit = nil }
        return afterCommit
      }
      work?()
    }

    func afterCurrentCommit(_ work: @escaping @Sendable () -> Void) {
      commit {
        if committing {
          afterCommit = work
        }
        else {
          // A client called update from its own supplied serial queue.
          DispatchQueue.global().async(execute: work)
        }
      }
    }

    func sync<R>(_ body: () -> R) -> R {
      if DispatchQueue.getSpecific(key: key) == true { return body() }
      return queue.sync(execute: body)
    }
  }

  /// A writable projection. Edits commit to the source and notify its readers.
  @Observable
  @MainActor
  public class State {
    @ObservationIgnored private weak var owner: AsyncObservableBase?
    private let storage: Storage

    fileprivate init(owner: AsyncObservableBase) {
      self.owner = owner
      storage = owner.storage
      storage.sync {
        if storage.displayed == nil { storage.displayed = .some(storage.current) }
        storage.state = self
      }
    }

    /// The value for display. Edits update the source while it exists and stay local afterward.
    public var value: T {
      get {
        access(keyPath: \.value)
        return storage.sync { storage.displayed ?? storage.current }
      }
      set {
        withMutation(keyPath: \.value) {
          let source = owner
          storage.commit {
            storage.displayed = .some(newValue)
            source?.update(newValue, updateObservable: false)
          }
        }
      }
    }

    fileprivate func invalidate() {
      withMutation(keyPath: \.value) {}
    }
  }

  /// Use with `@Bindable` to edit the value from a control. To only display it, read ``observable``.
  @MainActor
  public lazy var observableState = State(owner: self)

  /// The current value for SwiftUI. Reading it in the view body tracks changes on the main actor.
  @MainActor
  public var observable: T { observableState.value }

  private let storage: Storage
  let bufferingPolicy: AsyncStream<T>.Continuation.BufferingPolicy

  /// The original name for ``current``.
  public var raw: T { storage.sync { storage.current } }
  /// A synchronous snapshot from any actor. Reading it does not track changes.
  public var current: T { raw }

  // Registration, seeding, and publication share the commit order.
  package final func afterCurrentCommit(_ work: @escaping @Sendable () -> Void) {
    storage.afterCurrentCommit(work)
  }

  package final func synchronized<R>(_ body: () -> R) -> R {
    storage.sync(body)
  }

  /// Change the projected value immediately. Only invalidation crosses to
  /// the main actor. An older queued notification can never undo an edit.
  open func updateObservableValue(_ value: T) {
    storage.sync {
      storage.displayed = .some(value)
      guard let state = storage.state else { return }
      DispatchQueue.main.async { [weak state] in state?.invalidate() }
    }
  }

  /// Create a shared value and choose how to buffer updates.
  ///
  /// - Parameters:
  ///   - initialValue: The value before the first update.
  ///   - bufferingPolicy: What each stream retains for a slow reader. The default is unbounded.
  ///   - serialQueue: Use the default or supply a dedicated serial queue.
  public init(
    _ initialValue: T,
    bufferingPolicy: AsyncStream<T>.Continuation.BufferingPolicy = .unbounded,
    serialQueue: DispatchQueue = DispatchQueue(label: "AsyncObservable")
  ) {
    storage = Storage(initialValue, queue: serialQueue)
    self.bufferingPolicy = bufferingPolicy
  }

  /// Called synchronously in commit order. Avoid callbacks that wait for another queue.
  open func updateNotifiers(_ value: T) {}

  /// Replace the value and notify readers in commit order.
  ///
  /// - Parameters:
  ///   - value: The new value for ``current``.
  ///   - notifyObservers: Pass false to skip streams and persistence for this update.
  ///   - updateObservable: Pass false to leave an existing display value unchanged.
  public func update(_ value: T, notifyObservers: Bool = true, updateObservable: Bool = true) {
    storage.commit {
      storage.current = value
      if updateObservable { updateObservableValue(value) }
      if notifyObservers { updateNotifiers(value) }
    }
  }

  /// Transform the current value once, on the serial queue shared by all writes.
  /// If the closure writes to this observable, its returned value commits after the nested write.
  public func update(
    _ cb: @escaping (_ value: T) -> T,
    notifyObservers: Bool = true,
    updateObservable: Bool = true
  ) {
    storage.commit {
      let next = cb(storage.current)
      update(next, notifyObservers: notifyObservers, updateObservable: updateObservable)
    }
  }

  /// Edit a local copy and publish it when the closure returns.
  /// Reading ``current`` inside the closure returns the last committed value.
  public func mutate(
    _ cb: @escaping (_ value: inout T) -> Void,
    notifyObservers: Bool = true,
    updateObservable: Bool = true
  ) {
    storage.commit {
      var next = storage.current
      cb(&next)
      update(next, notifyObservers: notifyObservers, updateObservable: updateObservable)
    }
  }
}
