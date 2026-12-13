//===----------------------------------------------------------*- Swift -*-===//
//
// Created by DouKing on 2026/12/5.
// Copyright © 2026 DouKing. All rights reserved.
//
//===----------------------------------------------------------------------===//

import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

public struct JSPluginMacro: MemberMacro, MemberAttributeMacro, ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        guard let function = member.as(FunctionDeclSyntax.self) else { return [] }
        
        let names = function.attributes.compactMap { element -> Substring? in
            guard case .attribute(let attribute) = element else { return nil }
            return attribute.attributeName.trimmedDescription.split(separator: ".").last
        }
        
        guard names.contains("JSMethod"), !names.contains("MainActor") else { return [] }
        return ["@MainActor"]
    }
    
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard declaration.is(StructDeclSyntax.self) || declaration.is(ClassDeclSyntax.self) else {
            throw MacroExpansionErrorMessage("@JSPlugin can only be applied to a struct or class")
        }
        let (_, namespaceLiteral) = try routeName(in: node)
        var names = Set<String>()
        var cases: [String] = []
        for member in declaration.memberBlock.members {
            guard let function = member.decl.as(FunctionDeclSyntax.self) else { continue }
            for element in function.attributes {
                guard
                    case .attribute(let attribute) = element,
                    attribute.attributeName.trimmedDescription.split(separator: ".").last == "JSMethod"
                else { continue }
                
                let (name, literal) = try routeName(in: attribute)
                guard names.insert(name).inserted else {
                    throw MacroExpansionErrorMessage("Duplicate JS method: \(name)")
                }
                
                let parameters = function.signature.parameterClause.parameters
                guard parameters.count <= 2, parameters.allSatisfy({ $0.ellipsis == nil }) else { continue }
                var payloadCheck = ""
                var payload = "parameters"
                if let type = parameters.first?.type.trimmedDescription, !["Any?", "Swift.Any?"].contains(type) {
                    let asType = ["Any", "Swift.Any"].contains(type) ? "" : " as? (\(type))"
                    payloadCheck = "guard let payload = parameters\(asType) else { throw JSBridgeError.invalidPayload }\n"
                    payload = "payload"
                }
                let arguments = zip(parameters, [payload, "jsCall"]).map { parameter, value in
                    parameter.firstName.text == "_" ? value : "\(parameter.firstName.trimmedDescription): \(value)"
                }.joined(separator: ", ")
                
                let effects = function.signature.effectSpecifiers
                let awaitPrefix = effects?.asyncSpecifier == nil ? "" : "await "
                let returnType = function.signature.returnClause?.type
                let tupleType = returnType.flatMap { TupleExprSyntax($0) }
                let returnVoid = returnType == nil || tupleType?.elements.isEmpty == true || ["Void", "Swift.Void"].contains(returnType?.trimmedDescription ?? "")
                let qualifiedType = returnType?.as(MemberTypeSyntax.self)
                let returnsResult = returnType?.as(IdentifierTypeSyntax.self)?.name.text == "Result" || (qualifiedType?.name.text == "Result" && qualifiedType?.baseType.as(IdentifierTypeSyntax.self)?.name.text == "Swift")
                let tryPrefix = effects?.throwsClause != nil || returnsResult ? "try " : ""
                let invocation = "\(tryPrefix)\(awaitPrefix)self.\(function.name.trimmedDescription)(\(arguments))"
                let body = returnVoid ? "\(invocation)\nreturn nil" : "return \(invocation)\(returnsResult ? ".get()" : "")"
                cases.append("case \(literal):\n\(payloadCheck)\(body)")
            }
        }
        return [
            """
            public static var namespace: String { 
                \(raw: namespaceLiteral) 
            }
            """,
            """
            @MainActor public func dispatch(method: String, parameters: Any?, jsCall: @escaping JavaScriptPlugin.JSCall) async throws -> Any? {
                switch method {
                \(raw: cases.joined(separator: "\n"))
                default: throw JSBridgeError.unknownMethod(method)
                }
            }
            """
        ]
    }
    
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        [
            try ExtensionDeclSyntax("extension \(type): JavaScriptPlugin {}")
        ]
    }
}

public struct JSMethodMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        _ = try routeName(in: node)
        guard
            let function = declaration.as(FunctionDeclSyntax.self),
            let parent = context.lexicalContext.first,
            let attributes = parent.as(StructDeclSyntax.self)?.attributes ?? parent.as(ClassDeclSyntax.self)?.attributes,
            attributes.contains(where: { element in
                guard case .attribute(let attribute) = element else { return false }
                return attribute.attributeName.trimmedDescription.split(separator: ".").last == "JSPlugin"
            }),
            valideJSMethodParameters(function.signature.parameterClause.parameters),
            !function.modifiers.contains(where: {
                ["static", "class", "mutating"].contains($0.name.text)
            })
        else {
            throw MacroExpansionErrorMessage("@JSMethod requires an instance method inside @JSPlugin with no arguments or a payload and an optional callback")
        }
        return []
    }
    
    private static func valideJSMethodParameters(_ parameters: FunctionParameterListSyntax) -> Bool {
        parameters.count <= 2 && parameters.allSatisfy({ $0.ellipsis == nil })
    }
}

private func routeName(in node: AttributeSyntax) throws -> (String, String) {
    guard case .argumentList(let arguments) = node.arguments, arguments.count == 1,
          let literal = arguments.first?.expression.as(StringLiteralExprSyntax.self),
          let name = literal.representedLiteralValue, !name.isEmpty else {
        throw MacroExpansionErrorMessage("Expected a non-empty string literal")
    }
    return (name, literal.trimmedDescription)
}

@main
struct JSBridgeCompilerPlugin: CompilerPlugin {
    let providingMacros: [any Macro.Type] = [
        JSPluginMacro.self,
        JSMethodMacro.self,
    ]
}
