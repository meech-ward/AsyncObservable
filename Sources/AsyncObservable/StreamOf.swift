//  Copyright (c) 2021 Alamofire Software Foundation (http://alamofire.org/)
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to deal
//  in the Software without restriction, including without limitation the rights
//  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
//  copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in
//  all copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
//  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
//  THE SOFTWARE.
//

// Adapted from Alamofire https://github.com/Alamofire/Alamofire/blob/2e7a741fc2af29bd833eddd45ee8c461987ff250/Source/Features/Concurrency.swift#L905
#if compiler(<6.4)
  #if compiler(>=6.0)
    // Preserve the legacy public conformance on older compilers. Swift 6.4 supplies it.
    // swift-format-ignore: AvoidRetroactiveConformances
    @available(macOS 10.15, iOS 13, tvOS 13, watchOS 6, *)
    extension AsyncStream<Any>.Continuation.BufferingPolicy: @unchecked @retroactive Sendable {}
  #else
    @available(macOS 10.15, iOS 13, tvOS 13, watchOS 6, *)
    extension AsyncStream<Any>.Continuation.BufferingPolicy: @unchecked Sendable {}
  #endif
#endif

/// A sequence backed by Swift's `AsyncStream`. Get a new `stream` from an observable for each reader.
///
/// Cancellation may leave buffered values to process. Check cancellation before side effects.
@available(macOS 10.15, iOS 13, tvOS 13, watchOS 6, *)
public struct StreamOf<Element>: AsyncSequence, Sendable where Element: Sendable {
  /// The iterator that drives a loop over this stream.
  public typealias AsyncIterator = Iterator
  /// How many pending values to keep and which values to discard.
  public typealias BufferingPolicy = AsyncStream<Element>.Continuation.BufferingPolicy
  /// The producer can yield values to this continuation or finish the stream.
  public typealias Continuation = AsyncStream<Element>.Continuation

  #if compiler(<6.0)
    // Swift 5.9 cannot check a generic policy. Its cases carry only immutable Int limits.
    // Keep this assertion private so clients gain no additional conformances.
    private struct StoredPolicy: @unchecked Sendable {
      let value: BufferingPolicy
    }
    private let storedPolicy: StoredPolicy
    private var bufferingPolicy: BufferingPolicy { storedPolicy.value }
  #else
    private let bufferingPolicy: BufferingPolicy
  #endif
  private let onTermination: (@Sendable () -> Void)?
  private let builder: @Sendable (Continuation) -> Void
  private var continuation: AsyncStream<Element>.Continuation?
  private var stream: AsyncStream<Element>?

  /// Build a stream from a closure that receives its continuation.
  ///
  /// - Parameters:
  ///   - bufferingPolicy: What the stream retains while the reader is busy.
  ///   - buildStreamImmediately: Build on creation, or pass false to build on each iterator request.
  ///   - onTermination: Runs when the last copy of an iterator goes away.
  ///   - builder: Register the producer with the supplied continuation.
  public init(
    bufferingPolicy: BufferingPolicy = .unbounded,
    buildStreamImmediately: Bool = true,
    onTermination: (@Sendable () -> Void)? = nil,
    builder: @escaping @Sendable (Continuation) -> Void
  ) {
    #if compiler(<6.0)
      storedPolicy = StoredPolicy(value: bufferingPolicy)
    #else
      self.bufferingPolicy = bufferingPolicy
    #endif
    self.onTermination = onTermination
    self.builder = builder
    if buildStreamImmediately {
      let (stream, continuation) = getStreamAndContinuation()
      self.stream = stream
      self.continuation = continuation
    }
  }

  private func getStreamAndContinuation() -> (
    AsyncStream<Element>, AsyncStream<Element>.Continuation?
  ) {
    guard let s = stream, let c = continuation else {
      var continuation: AsyncStream<Element>.Continuation?
      let stream = AsyncStream<Element>(bufferingPolicy: bufferingPolicy) { innerContinuation in
        continuation = innerContinuation
        builder(innerContinuation)
      }
      return (stream, continuation)
    }
    return (s, c)
  }

  /// Create the iterator used by a `for await` loop.
  public func makeAsyncIterator() -> Iterator {
    let (stream, continuation) = getStreamAndContinuation()

    return Iterator(iterator: stream.makeAsyncIterator()) {
      continuation?.finish()
      onTermination?()
    }
  }

  /// Reads a stream one value at a time. Releasing the last copy finishes its stream.
  public struct Iterator: AsyncIteratorProtocol {
    private final class Token {
      private let onDeinit: () -> Void

      init(onDeinit: @escaping () -> Void) {
        self.onDeinit = onDeinit
      }

      deinit {
        onDeinit()
      }
    }

    private var iterator: AsyncStream<Element>.AsyncIterator
    private let token: Token

    init(iterator: AsyncStream<Element>.AsyncIterator, onCancellation: @escaping () -> Void) {
      self.iterator = iterator
      token = Token(onDeinit: onCancellation)
    }

    /// Wait for the next element, or return nil when the stream ends.
    public mutating func next() async -> Element? {
      await iterator.next()
    }
  }
}
