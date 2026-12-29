# AsyncObservable and AsyncEvents

**Release candidate** · The versioned installation instructions below apply after 2.0.0 ships. To evaluate this branch now, clone it and use the local package.

**2.0** · If you use 0.4.1 or 1.x, [check the stream and storage changes](MIGRATION.md) first.

Two independent Swift 6.4 products. Use AsyncObservable to share what is true now. Use [AsyncEvents](Events.md) to deliver individual occurrences to independent listeners. Use an ordinary return value for the outcome of a command.

If the next chunk of a file is read on demand, iterate the file directly. Await each write inside the loop so the reader sets the pace. A live meter can keep sending while a recorder is busy. Its display wants the latest reading, while the recorder needs both samples when the meter reports 72 twice.

~~~swift
public import AsyncObservable
internal import AsyncEvents

public actor Meter {
  @StateFeed(nil) public nonisolated var latest: Feed<Int?>

  @Events
  public func readings(capacity: Int = 64) -> AsyncThrowingStream<Int, any Error>

  public init() {}

  public func record(_ value: Int) {
    latestWriter.send(value)
    readingsWriter.send(value)
  }

  public func finish() {
    latestWriter.finish()
    readingsWriter.finish()
  }
}
~~~

Both macros generate private, immutable writers. The producer chooses when to send and finish. Register a recorder before the first measurement. A new recorder receives future readings. The display can read the current value immediately, including `nil` before the first sample.

| Need | Call | What happens |
| --- | --- | --- |
| Read once | `meter.latest.current` | Synchronous on any actor. No tracking. |
| Participate in Observation | `meter.latest.tracked` | Synchronous on MainActor. A surrounding tracking scope can observe changes. |
| Follow the latest value | `for await value in meter.latest.latestValues` | First pull samples current state. Each reader may skip intermediate values. |
| Keep repeated readings | `let stream = await meter.readings()` | Registers one reader on the actor before returning. [Consume with `for try await`](Events.md#consume). |

Each recorder has its own queue. If another sample arrives while 64 readings are queued at the default capacity, that recorder drains those 64 and then throws `EventDeliveryError.overflow`. Other readers continue. Use a durable log when a recorder must recover missing samples. State and events have independent lifetimes. A synchronous read can already be newer than the event being processed. Include any metadata that must match a reading in the event itself.

## Try it

From the package directory, run the following commands. The first uses the plain libraries. The other two enable the authoring plug-in.

~~~sh
swift test
swift test --traits Macros
swift run --package-path Examples/ReadingCheck
~~~

On macOS, run `bash Tests/MacroDiagnostics/check.sh -c release` to check the compiler diagnostics for stored defaults that require a newer OS. CI sets `ASYNC_OBSERVABLE_STRICT=1` to reject compiler warnings in these targets.

The [sample actor](Examples/ReadingCheck/Sources/ReadingKit/Inspection.swift) accepts two batches of millivolt readings. The [terminal app](Examples/ReadingCheck/Sources/ReadingCheck/Run.swift) starts two subscriptions before the work. The late state reader gets totals of three accepted and two rejected. The recorder receives 3200, 3200, 3100. The [two-slot preview](Examples/ReadingCheck/Sources/ReadingCheck/Preview.swift) reports overflow after the repeated 3200. The Apple build also compiles a [SwiftUI view](Examples/ReadingCheck/Sources/ReadingCheck/Report.swift).

## Add to a package

For a local checkout, place the checkout beside your package and add `.package(path: "../AsyncObservable", traits: ["Macros"])` to its dependencies. The [working sample](Examples/ReadingCheck/Package.swift) lives inside the checkout, so it uses a different relative path.

For the tagged release, use the following dependency. Omit `traits` if you only need the plain products.

~~~swift
.package(
  url: "https://github.com/meech-ward/AsyncObservable.git",
  from: "2.0.0",
  traits: ["Macros"]
)
~~~

Select the products your target uses in its `dependencies` array.

~~~swift
.product(name: "AsyncObservable", package: "AsyncObservable"),
.product(name: "AsyncEvents", package: "AsyncObservable"),
~~~

Omit `traits: ["Macros"]` for the explicit writer and event source. SwiftPM combines trait selections across dependencies. A library using these macros brings its compiler plug-in into clients’ builds. The plug-in uses SwiftSyntax 604.x. The plain products have no external runtime dependencies.

If your project opts into the `Macros` trait, Xcode may ask you to enable `AsyncObservableMacros`. Review the [plug-in source](Sources/AsyncObservableMacros/) at the resolved package revision, then enable it in Xcode if you trust that revision. The plain products work without the plug-in.

With strict member imports, a client using the members of a public `Feed` needs `import AsyncObservable`. A domain-specific reader can keep that detail internal. The event method returns a native Swift type, so consumers can use the event API without importing AsyncEvents.

## Publish state

Use `@StateFeed` for a declaration-time default on an actor or a final class with a single serial owner. The field must be an explicitly typed `nonisolated var`. It has no setter. The macro reserves `latestWriter` and `_latest` for a property called `latest`. Use the writer in the same file. Keep its storage private and use `send` for updates. Spell enum defaults in full, for example `@StateFeed(Phase.idle)`. The macro argument has no contextual enum type.

The writer is created with its owner. If a default requires a newer OS, annotate the owner with `@available` or guard initialization explicitly. A member-level annotation cannot protect the owner's initialization. For an `@Observable` owner, use `@StateFeed(false) @ObservationIgnored nonisolated var muted: Feed<Bool>` in that order. The feed supplies its own observation.

For a value passed to the initializer, bind the writer and feed directly. This also works with the macro trait disabled.

~~~swift
public actor Counter {
  private let countWriter: Writer<Int>
  public nonisolated let count: Feed<Int>

  public init(startingAt start: Int = 0) {
    countWriter = Writer(start)
    count = countWriter.feed
  }

  public func increment() -> Bool {
    countWriter.send(count.current + 1)
  }

  public func finish() { countWriter.finish() }
}
~~~

A send after finish returns false. A successful send commits one value atomically. The actor serializes a read followed by a write in one synchronous turn. Validate before publishing and check assumptions again after suspension. Prefer immutable payloads or independent value copies. A Sendable reference can still change.

## Follow state

~~~swift
let counter = Counter()
let values = counter.count.latestValues
_ = await counter.increment()
_ = await counter.increment()
await counter.finish()

for await count in values {
  print(count) // 2
}
~~~

Saving `latestValues` or making an iterator does not freeze the initial value. The first pull samples the newest version available then. Each later pull returns the newest unseen version or suspends until another send or finish. Every accepted send advances the version, even for equal values. A reader can see the same value twice.

For a job like the sample [Inspection](Examples/ReadingCheck/Sources/ReadingKit/Inspection.swift), capture just its values if the observer should let the job disappear. Capturing the job inside the task can keep the writer alive.

~~~swift
let follower = Task { [values = job.progress.latestValues] in
  for await batch in values {
    print(batch.processed)
  }
}
// Cancel when this reader loses interest.
follower.cancel()
~~~

## Track a read

Keep the feed alive until queued invalidations have run. A manual Observation callback can be skipped after the last reference disappears. Use a command result or the sequence for completion.

Bind one value per decision. A worker can commit between synchronous reads. Publish fields that must agree together and read them together.

~~~swift
var body: some View {
  let batch = job.progress.tracked
  Text("\(batch.processed) readings, \(batch.rejected) rejected")
}
~~~

The first render can read work that has already finished. No extra copy in `@State` is needed. Reading `tracked` arms a coalesced main-actor invalidation, even outside a tracking scope. Several sends can share one invalidation. Use `current` for reads that should have no effect on tracking. For manual `withObservationTracking` callbacks, use weak capture when retaining the feed would create a cycle that depends on another mutation to break it.

## Completion, cancellation and cost

- Every feed starts with a value. Use `Writer<Reading?>(nil)` for known absence. An optional nil element is distinct from the end of iteration.
- `finish()` is idempotent. Releasing the writer also closes the feed. Later sends return `false`. An uncancelled iterator delivers its final unseen version once and then ends. A retained feed still has a current value. Publish a terminal state before finishing if readers need to see one.
- Cancellation ends that iterator when noticed. A concurrent pull may already have obtained a value. Ending a loop neither stops the job nor establishes success.
- The feed and its sequence both keep the latest payload. A stored iterator releases its feed on terminal nil. An idle copy can still read independently.
- A slow reader consumes no replay buffer. Each suspended reader adds one waiter. The sender wakes all current waiters after unlocking. Work scales with the number of waiters. A ready pull can return without yielding the actor.

## Platforms

Swift 6.4, iOS 18, macOS 15, tvOS 18, watchOS 11 and visionOS 2. The runtime uses Synchronization. The tracked getter is available where Observation can be imported.

The versions above are deployment targets. Tests ran with Swift 6.4 on macOS and Linux, including the optional macros. The Apple SDK checks include all five destinations. Runtime coverage varies by platform.
