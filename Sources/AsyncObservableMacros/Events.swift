#if Macros
  import SwiftSyntax
  import SwiftSyntaxBuilder
  import SwiftSyntaxMacros

  struct Events: PeerMacro, BodyMacro {
    private static func isSwiftType(_ type: TypeSyntax, named name: String, allowAny: Bool = false) -> Bool {
      var tokens = type.tokens(viewMode: .sourceAccurate).map(\.text)
      if allowAny && tokens.first == "any" { tokens.removeFirst() }
      return tokens == [name] || tokens == ["Swift", ".", name] || tokens == ["Swift", "::", name]
    }

    private static func details(_ declaration: some DeclSyntaxProtocol) throws -> (String, TypeSyntax, Bool) {
      guard let function = declaration.as(FunctionDeclSyntax.self),
        function.body == nil, function.signature.effectSpecifiers == nil,
        function.genericParameterClause == nil, function.genericWhereClause == nil,
        !function.name.text.hasPrefix("`"),
        let arguments = parameters(function.signature.returnClause?.type, module: "Swift", name: "AsyncThrowingStream"),
        arguments.count == 2, let element = arguments.first?.argument.as(TypeSyntax.self),
        let failure = arguments.last?.argument.as(TypeSyntax.self),
        isSwiftType(failure, named: "Error", allowAny: true),
        function.signature.parameterClause.parameters.count == 1,
        let parameter = function.signature.parameterClause.parameters.first,
        parameter.firstName.text == "capacity", parameter.secondName == nil,
        parameter.ellipsis == nil, isSwiftType(parameter.type, named: "Int")
      else {
        throw MacroExpansionErrorMessage(
          "Use a method without a body, such as func lines(capacity: Int = 64) -> AsyncThrowingStream<String, any Error>."
        )
      }
      try checkInstance(function.modifiers)
      try checkAvailability(function.attributes)
      return (function.name.text, element.trimmed, function.modifiers.contains { $0.name.text == "nonisolated" })
    }

    static func expansion(
      of node: AttributeSyntax,
      providingPeersOf declaration: some DeclSyntaxProtocol,
      in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
      try checkOwner(context)
      let (name, value, immediate) = try details(declaration)
      var arguments: LabeledExprListSyntax = []
      if case .argumentList(let args) = node.arguments { arguments = args }
      if !immediate {
        return ["private let \(raw: name)Writer = AsyncEvents.EventSource<\(value)>(\(arguments))"]
      }
      // The nonisolated method needs a separate immutable registration handle.
      return [
        "private let \(raw: name)Writer: AsyncEvents.EventSource<\(value)>",
        "private nonisolated let _\(raw: name): AsyncEvents.EventSubscriptions<\(value)>",
        """
        private var \(context.makeUniqueName("setup")): Void = () {
          @storageRestrictions(initializes: \(raw: name)Writer, _\(raw: name))
          init(initialValue) {
            let writer = AsyncEvents.EventSource<\(value)>(\(arguments))
            self._\(raw: name) = writer.subscriptions
            self.\(raw: name)Writer = writer
          }
          get { () }
        }
        """,
      ]
    }

    static func expansion(
      of node: AttributeSyntax,
      providingBodyFor declaration: some DeclSyntaxProtocol & WithOptionalCodeBlockSyntax,
      in context: some MacroExpansionContext
    ) throws -> [CodeBlockItemSyntax] {
      guard let (name, _, immediate) = try? details(declaration) else { return [] }
      if immediate { return ["return _\(raw: name).subscribe(capacity: capacity)"] }
      return ["return \(raw: name)Writer.subscribe(capacity: capacity)"]
    }
  }
#endif
