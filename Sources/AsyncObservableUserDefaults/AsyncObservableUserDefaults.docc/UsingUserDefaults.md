# Using UserDefaults with AsyncObservable

Learn how to use AsyncObservableUserDefaults to persist observable values.

## Overview

AsyncObservableUserDefaults provides a seamless integration between AsyncObservable and UserDefaults, allowing you to create observable properties that automatically persist their values.

## Basic Usage

First, import the module:

```swift
import AsyncObservableUserDefaults
```

Create a persisted observable with a key and initial value:

```swift
let settings = AsyncObservableUserDefaults(key: "app.settings", initialValue: AppSettings.default)
```

This works just like a regular AsyncObservable, but it saves JSON data to UserDefaults when encoding succeeds and notifications are enabled.

## Supported Types

AsyncObservableUserDefaults accepts `Sendable` values that conform to `Codable`:

- Basic types: String, Int, Double, Bool
- Collections: Array, Dictionary, Set (of Codable types)
- Custom types that conform to Codable

```swift
struct UserPreferences: Codable, Sendable {
    var darkMode: Bool
    var fontSize: Int
    var accentColor: String
}

let preferences = AsyncObservableUserDefaults(
    key: "user.preferences", 
    initialValue: UserPreferences(darkMode: false, fontSize: 14, accentColor: "blue")
)
```

## Custom UserDefaults

By default, AsyncObservableUserDefaults uses `UserDefaults.standard`, but you can provide a custom UserDefaults instance:

```swift
let appGroupDefaults = UserDefaults(suiteName: "group.com.example.app")!
let sharedData = AsyncObservableUserDefaults(
    key: "shared.data",
    initialValue: SharedData.empty,
    userDefaults: appGroupDefaults
)
```

## Handling Default Values

A missing key uses the initial value. To store it immediately, pass `saveImmediately: true`.

```swift
// If "tutorial.completed" doesn't exist in UserDefaults,
// it will be initialized with false and then stored
let tutorialCompleted = AsyncObservableUserDefaults(key: "tutorial.completed", initialValue: false, saveImmediately: true)
```