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

/// An asynchronous sequence generated from an underlying `AsyncStream`.
/// Taken from Alamofire https://github.com/Alamofire/Alamofire/blob/2e7a741fc2af29bd833eddd45ee8c461987ff250/Source/Features/Concurrency.swift#L905
/// Modified slightly
/// Cancellation can still drain buffered values. Check cancellation before side effects.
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

@available(macOS 10.15, iOS 13, tvOS 13, watchOS 6, *)
public struct StreamOf<Element>: AsyncSequence, Sendable where Element: Sendable {
  public typealias AsyncIterator = Iterator
  public typealias BufferingPolicy = AsyncStream<Element>.Continuation.BufferingPolicy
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

  public func makeAsyncIterator() -> Iterator {
    let (stream, continuation) = getStreamAndContinuation()

    return Iterator(iterator: stream.makeAsyncIterator()) {
      continuation?.finish()
      onTermination?()
    }
  }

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

    public mutating func next() async -> Element? {
      await iterator.next()
    }
  }
}
