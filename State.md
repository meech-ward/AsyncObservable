# State

A feed answers “what's the value now?” Read `current` for a snapshot, `tracked` for SwiftUI or `latestValues` in a loop. If skipping an update changes the result, see [events](Events.md).

## Publish state

The actor keeps a private writer and shares its read-only feed. Use this form when the starting value comes from the initializer.

~~~swift
public import AsyncObservable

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

The actor reads and replaces the count in one synchronous turn. If you suspend between those steps, check your assumptions again before writing. Validate a change before publishing it.

- Every feed starts with a value. Use `Writer<Reading?>(nil)` when you have no reading yet. A loop can receive `nil` as a value and keep going.
- A send replaces one complete snapshot atomically. Publish fields that must agree together. Prefer immutable data or independent value copies. A `Sendable` reference can still change.
- Each accepted send advances the version, even if the value is equal. Readers can see the same value twice. Use [events](Events.md) to record individual occurrences.
- Import `AsyncObservable` wherever you use a feed's members with strict member imports. A domain-specific method can hide that detail if callers only need the value.

## Use a macro

For a default you can supply at the declaration, enable the [Macros trait](README.md#install). `@StateFeed` declares the writer for you.

~~~swift
import AsyncObservable

actor Player {
  enum Phase: Sendable { case stopped, playing }

  @StateFeed(Phase.stopped) nonisolated var phase: Feed<Phase>

  func play() { phaseWriter.send(.playing) }
}
~~~

- Use a typed `nonisolated var`. The generated property has no setter.
- The macro reserves `phaseWriter` and `_phase`. Use the private writer in the same file.
- Spell out `Phase.stopped`. The argument has no contextual enum type.
- Use an actor or a final class with one serial owner.
- In an app target that defaults declarations to the main actor, declare independent payloads with `nonisolated struct` so their initializers can run on the publisher's actor.
- If the default requires a newer OS, put `@available` on the owner or guard initialization explicitly. A property annotation alone cannot guard construction of the writer.

On an `@Observable` owner, the feed handles its own observation. Keep the attributes in this order.

~~~swift
import AsyncObservable
import Observation

@MainActor @Observable final class Mixer {
  @StateFeed(false) @ObservationIgnored nonisolated var muted: Feed<Bool>
}
~~~

## Show it in SwiftUI

~~~swift
import AsyncObservable
import SwiftUI

nonisolated struct Batch: Sendable {
  var processed = 0
  var rejected = 0
}

struct BatchLabel: View {
  let progress: Feed<Batch>

  var body: some View {
    let batch = progress.tracked
    Text("\(batch.processed) readings, \(batch.rejected) rejected")
  }
}
~~~

**Read once per decision.** A worker can publish between two synchronous reads. The view above always shows two counts from the same batch, including on the first render if the work has already finished. You don't need another copy in `@State`.

Reading `tracked` on the main actor requests a refresh on a subsequent send, even outside a tracking scope. Several sends can share one refresh. For a read that shouldn't affect tracking, use `current`.

If you use `withObservationTracking` manually, keep the feed alive until queued callbacks run. A callback can be skipped if the feed goes away. Use a weak capture if a strong capture would create a cycle until the next change. Use a command result or sequence for completion.

## Follow state

Try this inside an async function with the counter above.

~~~swift
let counter = Counter()
let counts = counter.count.latestValues
_ = await counter.increment()
_ = await counter.increment()
await counter.finish()

for await count in counts {
  print(count) // 2
}
~~~

Saving `latestValues` or making an iterator doesn't freeze the first sample. Each iterator reads the current value on its first pull. After that, it returns the latest unseen version or waits for a send or finish.

A reader that captures only the sequence can let the owner go away. Capturing the owner itself may keep its writer alive.

~~~swift
let follower = Task { [counts = counter.count.latestValues] in
  for await count in counts { print(count) }
}
// When this reader loses interest
follower.cancel()
~~~

## Finish

- Releasing the writer closes the feed. Call `finish()` to close it sooner. Repeated calls are safe. Later sends return `false`.
- An uncancelled iterator delivers its last unseen version once and ends. A retained feed still has its final value.
- Cancellation ends that iterator when noticed. A concurrent pull may already have obtained a value. Ending a loop neither stops the job nor proves it succeeded. Publish a final state first if readers need the outcome.

## Cost

Each read takes a short lock. The feed and sequence retain the latest payload. Each iterator releases its feed on terminal nil. Copies can still read independently.

A slow reader builds no replay buffer. Each suspended reader adds one waiter. After unlocking, a send wakes all current waiters, so work scales with the number waiting. A ready pull can return without yielding the actor.
