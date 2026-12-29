# Check a change

From the package directory, run the following commands. The first uses the plain libraries. The other two enable the optional macros.

~~~sh
swift test
swift test --traits Macros
swift run --package-path Examples/ReadingCheck
~~~

On macOS, run `bash Tests/MacroDiagnostics/check.sh -c release` to check the compiler diagnostics for stored defaults that require a newer OS. CI sets `ASYNC_OBSERVABLE_STRICT=1` to reject compiler warnings in these targets.

The [sample actor](Examples/ReadingCheck/Sources/ReadingKit/Inspection.swift) accepts two batches of millivolt readings. The [terminal app](Examples/ReadingCheck/Sources/ReadingCheck/Run.swift) starts two subscriptions before the work. The late state reader gets totals of three accepted and two rejected. The recorder receives 3200, 3200, 3100. The [two-slot preview](Examples/ReadingCheck/Sources/ReadingCheck/Preview.swift) reports overflow after the repeated 3200. The Apple build also compiles a [SwiftUI view](Examples/ReadingCheck/Sources/ReadingCheck/Report.swift).
