#if Macros
  /// Declares a read-only feed and a private writer on an actor or a final class with one serial owner.
  ///
  /// For a property named `progress`, call `progressWriter.send(value)` to publish
  /// and `progressWriter.finish()` to close the feed before the actor is released.
  /// Use an explicit writer and feed when initialization needs arguments.
  @attached(peer, names: suffixed(Writer), prefixed(_))
  @attached(accessor, names: named(get))
  public macro StateFeed(_ initial: Any?) = #externalMacro(module: "AsyncObservableMacros", type: "StateFeed")
#endif
