# Streaming Values

Learn how to work with AsyncObservable's streaming capabilities.

## Overview

One of ``AsyncObservable``'s key features is its ability to provide an async stream of values. This allows you to observe value changes over time using Swift's modern concurrency system.

## Basic Streaming

Every ``AsyncObservable`` instance provides a ``AsyncObservable/stream`` property that returns a ``StreamOf`` instance for asynchronous iteration:

```swift
let counter = AsyncObservable(0)
let updates = counter.stream

Task {
    for await value in updates {
        print("Counter: \(value)")
    }
}

// Somewhere else in your code
counter.update(1) // Prints "Counter: 1"
counter.update(2) // Prints "Counter: 2"
```

The stream registers when you access it. Each reader gets the current value followed by published updates, subject to its buffering policy.

## Stream Lifecycle

Create a new stream for each reader. Leaving the loop releases its iterator when the last copy goes away. A buffered stream may still have queued values. Cancel the task when its owner finishes. Releasing the source alone does not guarantee that a waiting reader wakes.

## Stream Cancellation

Cancelling the task can still leave buffered values to process. Check cancellation before side effects.

```swift
let counter = AsyncObservable(0)
let task = Task {
    for await value in counter.stream {
        guard !Task.isCancelled else { return }
        print(value)
    }
}

// Later, when you want to stop observing
task.cancel()
```

## Buffering Behavior

By default, streams use an `.unbounded` buffering policy, which means they will "collect" all values as they are emitted, even if you haven't started iterating yet:

```swift
let counter = AsyncObservable(0)
let stream = counter.stream // Already buffering the initial value (0)

counter.update(1) // Buffered
counter.update(2) // Buffered
counter.update(3) // Buffered

Task {
    for await value in stream {
        print(value) // Prints: 0, 1, 2, 3, ...
    }
}
```

You can control this behavior by specifying a different buffering policy:

```swift
// Only buffer the most recent value
let counter = AsyncObservable(0, bufferingPolicy: .bufferingNewest(1))
```