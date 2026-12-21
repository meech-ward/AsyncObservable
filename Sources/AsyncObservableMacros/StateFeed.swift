#if Macros
  import SwiftSyntax
  import SwiftSyntaxBuilder
  import SwiftSyntaxMacros

  struct StateFeed: PeerMacro, AccessorMacro {
    private static func field(_ declaration: some DeclSyntaxProtocol) throws -> (String, TypeSyntax) {
      guard let variable = declaration.as(VariableDeclSyntax.self),
        variable.bindingSpecifier.text == "var",
        variable.bindings.count == 1, let field = variable.bindings.first,
        field.initializer == nil, field.accessorBlock == nil,
        let name = field.pattern.as(IdentifierPatternSyntax.self)?.identifier.text,
        !name.hasPrefix("`"), !name.hasPrefix("$")
      else { throw MacroExpansionErrorMessage("Write one var and pass the initial value to @StateFeed.") }
      try checkInstance(variable.modifiers)
      try checkAvailability(variable.attributes)
      guard variable.modifiers.contains(where: { $0.name.text == "nonisolated" }),
        let arguments = parameters(field.typeAnnotation?.type, module: "AsyncObservable", name: "Feed"),
        arguments.count == 1, let value = arguments.first?.argument.as(TypeSyntax.self)
      else { throw MacroExpansionErrorMessage("Use nonisolated var \(name): Feed<Value>.") }
      return (name, value.trimmed)
    }

    static func expansion(
      of node: AttributeSyntax,
      providingPeersOf declaration: some DeclSyntaxProtocol,
      in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
      try checkOwner(context)
      let (name, value) = try field(declaration)
      guard case .argumentList(let args) = node.arguments, args.count == 1,
        let initial = args.first?.expression.trimmed
      else { throw MacroExpansionErrorMessage("Supply an initial value to @StateFeed.") }
      // An init accessor binds two immutable properties from one evaluation of the default.
      // Only the resulting feed can leave the actor. Its writer never becomes Sendable.
      return [
        "private let \(raw: name)Writer: AsyncObservable.Writer<\(value)>",
        "private nonisolated let _\(raw: name): AsyncObservable.Feed<\(value)>",
        """
        private var \(context.makeUniqueName("setup")): \(value) = \(initial) {
          @storageRestrictions(initializes: \(raw: name)Writer, _\(raw: name))
          init(initialValue) {
            let writer = AsyncObservable.Writer<\(value)>(initialValue)
            self._\(raw: name) = writer.feed
            self.\(raw: name)Writer = writer
          }
          get { _\(raw: name).current }
        }
        """,
      ]
    }

    static func expansion(
      of node: AttributeSyntax,
      providingAccessorsOf declaration: some DeclSyntaxProtocol,
      in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
      guard let (name, _) = try? field(declaration) else { return [] }
      return ["get { _\(raw: name) }"]
    }
  }
#endif
