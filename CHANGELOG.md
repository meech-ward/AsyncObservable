# Changelog

## 2.0.0

This is a breaking update. See the [migration guide](MIGRATION.md) before replacing a 0.4.1 or 1.x stream.

- AsyncObservable separates private publication through `Writer` from public reads through `Feed`. Choose `current`, `tracked` or `latestValues` for state.
- AsyncEvents adds independent, bounded subscriptions for repeated events. A slow reader drains its accepted events before receiving an overflow error.
- The optional `Macros` trait enables `@StateFeed` and `@Events`.
- The former observable classes, read-only protocols, `StreamOf` and AsyncObservableUserDefaults product were removed in 2.0.
- Swift tools 6.4 and [new platform minimums](README.md#platforms) are required.

## 1.0.0 · Maintenance

The maintenance release retains the previous state and defaults products. It fixes overlapping updates, observer lifetime and display synchronization while preserving the JSON format.

## 0.4.1 · 2025-03-09

Removed terminated continuations when publishing updates.

## 0.4.0 · 2025-03-09

Added `AsyncObservableUnwrapped` and DocC documentation. Replaced `unwrappedStream()` with the new type’s `stream` property and introduced the `current` spelling.

## 0.3.2 · 2025-03-08

Made `unwrappedStream()` public.

## 0.3.1 · 2025-03-08

Added `unwrappedStream()` to skip nil values.

## 0.3.0 · 2025-03-08

Renamed `value`, `valueObservable` and `valueStream` to `raw`, `observable` and `stream`.

## 0.2.1 · 2025-03-07

Added `AsyncObservableReadOnly`.

## 0.2.0 · 2025-03-07

Added Linux compilation support.

## 0.0.1

Initial release.
