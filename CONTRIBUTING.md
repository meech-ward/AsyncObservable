# Check a change

Run `swift test -c release -j 2` from this package using a toolchain that provides Swift Testing.

The manifest’s Swift tools 5.9 declaration controls how SwiftPM reads it. Tests ran with Apple Swift 6.3.3 and 6.4. Separate Linux clients exercised both products with Swift 5.9.2 and 6.0.3. The oldest Apple compilers and OS versions remain unverified.
