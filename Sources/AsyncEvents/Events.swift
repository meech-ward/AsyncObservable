#if Macros
  /// Declares a subscription to future events. Each call creates its own bounded stream.
  ///
  /// Write a method like `@Events func lines(capacity: Int = 64) -> AsyncThrowingStream<String, any Error>`.
  /// Publish via `linesWriter.send(line)`. Call `linesWriter.finish()` when production ends.
  /// The name `linesWriter` is reserved in the enclosing type.
  ///
  /// Registration normally runs on the owner. Add `nonisolated` to register immediately
  /// from any actor, including during a burst. This additionally reserves `_lines`.
  /// Use an explicit EventSource for initial replay or other work during registration.
  @attached(peer, names: prefixed(_), suffixed(Writer))
  @attached(body)
  public macro Events(
    overflow: any Error = EventDeliveryError.overflow,
    invalidCapacity: any Error = EventDeliveryError.invalidCapacity
  ) = #externalMacro(module: "AsyncObservableMacros", type: "Events")
#endif
