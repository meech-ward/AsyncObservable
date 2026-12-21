#if Macros
  import SwiftSyntax
  import SwiftSyntaxMacros

  /// The private writer needs one owner. Swift checks isolation and Sendable conformance.
  func checkOwner(_ context: some MacroExpansionContext) throws {
    if context.lexicalContext.first?.is(ActorDeclSyntax.self) == true { return }
    if let owner = context.lexicalContext.first?.as(ClassDeclSyntax.self),
      owner.modifiers.contains(where: { $0.name.text == "final" })
    {
      return
    }
    throw MacroExpansionErrorMessage("Declare this member directly inside an actor or a final class.")
  }

  // Defaults and error factories move into stored properties. Their initializers
  // run on every construction, even if the public member is never accessed.
  func checkAvailability(_ attributes: AttributeListSyntax) throws {
    for element in attributes {
      if let directive = element.as(IfConfigDeclSyntax.self) {
        for branch in directive.clauses {
          if let nested = branch.elements?.as(AttributeListSyntax.self) {
            try checkAvailability(nested)
          }
        }
      }
      guard let attribute = element.as(AttributeSyntax.self),
        attribute.attributeName.trimmedDescription == "available",
        case .availability(let arguments) = attribute.arguments
      else { continue }
      for argument in arguments {
        if let platform = argument.argument.as(PlatformVersionSyntax.self), platform.version != nil,
          platform.platform.text != "swift"
        {
          throw availabilityError
        }
        if let labeled = argument.argument.as(AvailabilityLabeledArgumentSyntax.self),
          labeled.label.text == "introduced"
        {
          throw availabilityError
        }
      }
    }
  }

  private var availabilityError: MacroExpansionErrorMessage {
    MacroExpansionErrorMessage(
      "The writer is initialized with its owner. Move @available to the enclosing type or use explicitly guarded storage."
    )
  }

  func checkInstance(_ modifiers: DeclModifierListSyntax) throws {
    for modifier in modifiers {
      switch modifier.name.text {
      case "open", "public", "package", "internal", "fileprivate", "private", "nonisolated":
        if modifier.detail == nil { continue }
      default: break
      }
      throw MacroExpansionErrorMessage(
        "Unsupported modifier '\(modifier.trimmedDescription)'. Use a read-only instance member."
      )
    }
  }

  func parameters(_ type: TypeSyntax?, module: String, name: String) -> GenericArgumentListSyntax? {
    if let bare = type?.as(IdentifierTypeSyntax.self), bare.name.text == name {
      return bare.genericArgumentClause?.arguments
    }
    if let qualified = type?.as(MemberTypeSyntax.self),
      qualified.baseType.trimmedDescription == module, qualified.name.text == name
    {
      return qualified.genericArgumentClause?.arguments
    }
    return nil
  }
#endif
