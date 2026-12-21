// Some SwiftPM root builds also visit inactive targets. Without the trait,
// this executable has no work to do and the package resolves no SwiftSyntax.
#if Macros
  import SwiftCompilerPlugin
  import SwiftSyntaxMacros

  struct Plugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [StateFeed.self, Events.self]
  }

  try Plugin.main()
#endif
