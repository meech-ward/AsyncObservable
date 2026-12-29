# AsyncEvents

Use a named subscription when independent readers need the same future events. Each consumer receives a native `AsyncThrowingStream`. One stream per reader lets a full buffer end one subscription independently. For one reader, an ordinary stream and a loop may be enough.

## Use a macro for future events

Enable the [Macros trait](README.md#install) in the publishing package.

~~~swift
internal import AsyncEvents

public actor Build {
  public enum Problem: Error { case slowReader, badCapacity }

  @Events(overflow: Problem.slowReader, invalidCapacity: Problem.badCapacity)
  public func lines(capacity: Int = 64) -> AsyncThrowingStream<String, any Error>

  public init() {}
  func received(_ line: String) { linesWriter.send(line) }
  func completed() { linesWriter.finish() }
}
~~~

The method name, default capacity and return type are part of the visible API. Plain `@Events` uses EventDeliveryError. The optional arguments map capacity failures to domain errors that the consumer can handle with a single domain import. The method reserves the private `linesWriter` name. Use an actor or a final class whose publication is serialized.

Custom error factories run when the owner is initialized. Put OS version requirements on the owner or use an explicit event source with guarded initialization.

Registration starts when the method runs on its owner. A caller waiting to enter a busy actor can miss earlier events. If it must register independently, declare `nonisolated func lines(capacity: Int = 64) -> AsyncThrowingStream<String, any Error>` with `@Events`. That variant reserves an additional private `_lines` handle. The caller can register synchronously even while the owner is busy. A send already in progress can precede the new listener.

## Write the body when the subscription has a policy

For a current phase followed by future transitions, register and capture the first value in the same actor turn. The initial value consumes one slot. This example needs no macro.

~~~swift
internal import AsyncEvents

public actor Connection {
  public enum Phase: Sendable { case disconnected, connecting, connected }
  private var phase = Phase.disconnected
  private let transitionsWriter = EventSource<Phase>()

  public init() {}

  public func transitions(capacity: Int = 64) -> AsyncThrowingStream<Phase, any Error> {
    transitionsWriter.subscribe(capacity: capacity, initial: phase)
  }

  func changed(to next: Phase) {
    phase = next
    transitionsWriter.send(next)
  }
}
~~~

Use an explicit method for permission checks, filtering or coordinating registration with activation. The caller can keep the same method signature if a simple subscription later needs a custom body.

## Consume

Make one subscription per consumer. Registration occurs inside the call, before it returns. Subscribe before triggering work if the first event matters.

~~~swift
let log = await build.lines(capacity: 128)
for try await line in log {
  try Task.checkCancellation()
  print(line)
}
// Cancellation can end the loop without delivering another line.
try Task.checkCancellation()
~~~

## Contract

- Keep the noncopyable source private to one serial owner. Send and finish synchronously in the order the owner accepts events. Avoid overlapping or reentrant publication. The mutex coordinates registration and removal. It cannot decide the order of competing publishers.
- A positive capacity bounds the number of queued elements for that reader. If the next offer fails, the reader drains its buffered events and then gets an overflow error. Duplicates stay distinct. Nothing blocks the producer waiting for a slow subscriber. Each send does work for each active reader.
- A future-only subscription has no initial replay. An owner can explicitly supply an initial value, which consumes a buffer slot. The source holds no current application value. To start with an optional nil element, use `initial: .some(nil)`.
- By default, invalid capacity and overflow use `EventDeliveryError`. Supply domain errors in the initializer if callers should recognize them without importing this module. The public sequence is a native `AsyncThrowingStream`. A caller can use a domain subscription method without importing AsyncEvents. Import the module to name `EventDeliveryError` directly.
- Use `failSubscribers(throwing:)` for a recoverable gap that invalidates current readers. A fresh subscription can then start. Use `finish(throwing:)` for permanent closure. A later valid subscription ends without replay. Releasing the source also finishes it.
- Most callers only need the owner's subscribe method. The separate `subscriptions` handle can be shared across actors to register immediately without awaiting the owner. It grants no publication authority. A concurrent subscription might fall on either side of an event.
- Scope each stream and iterator to its consuming task. Cancel the task to stop waiting. A task can still receive buffered elements after cancellation. An early break with a retained stream can leave the subscription active. Stopping a reader does not stop the underlying work.
- The buffer bounds local delivery only. Neither a normal end nor a successful send establishes complete recording across device loss, cancellation, a crash or a slow upstream adapter. A state read can already be newer than an event being processed, so include matching metadata in the event itself. Use a durable log and cursor if readers need to recover missed samples.

If the next chunk of a file is read on demand, iterate the file directly. Await each write inside the loop so the reader sets the pace.

The [event delivery tests](Tests/AsyncEventsTests/DeliveryTests.swift) use controlled scheduling and known input. A production integration must define its own failure, shutdown and upstream loss policies.
