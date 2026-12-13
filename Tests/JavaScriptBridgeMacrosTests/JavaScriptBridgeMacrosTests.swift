//===----------------------------------------------------------*- Swift -*-===//
//
// Created by DouKing on 2026/12/5.
// Copyright © 2026 DouKing. All rights reserved.
//
//===----------------------------------------------------------------------===//

import Testing
import JavaScriptBridgeMacros
@_spi(Testing)
import SwiftSyntaxMacrosGenericTestSupport

struct JavaScriptBridgeMacrosTests {

    @Test(arguments: ["struct", "final class"])
    func pluginGeneratesNamespaceDispatchAndConformance(_ declarationKind: String) async throws {
        assertExpansion(
            """
            @JSPlugin("app")
            \(declarationKind) AppPlugin {
                @JSMethod("hello")
                func hello() {}
                @MainActor
                @JSMethod("ping")
                func handlePing(parameters: Any) -> Result<Any?, Never> { .success(parameters) }
                @JSMethod("callback")
                func handleCallback(parameters: Any?, jsCall: JavaScriptPlugin.JSCall) async -> Result<Any?, Never> { .success(nil) }
                @JSMethod("log")
                func log(_ parameters: Any?, jsCall: JavaScriptPlugin.JSCall) {}
                @JSMethod("flush")
                func flush(_ parameters: String) async throws -> Void {}
                @JSMethod("reset")
                func reset() -> () {}
                @JSMethod("value")
                func value(parameters: Any?) async throws(AppError) -> Any? { parameters }
                func hidden(parameters: Any?) -> Result<Any, Never> { .success(parameters ?? 0) }
            }
            """,
            expandedSource: """
            \(declarationKind) AppPlugin {
                @MainActor
                func hello() {}
                @MainActor
                func handlePing(parameters: Any) -> Result<Any?, Never> { .success(parameters) }
                @MainActor
                func handleCallback(parameters: Any?, jsCall: JavaScriptPlugin.JSCall) async -> Result<Any?, Never> { .success(nil) }
                @MainActor
                func log(_ parameters: Any?, jsCall: JavaScriptPlugin.JSCall) {}
                @MainActor
                func flush(_ parameters: String) async throws -> Void {}
                @MainActor
                func reset() -> () {}
                @MainActor
                func value(parameters: Any?) async throws(AppError) -> Any? { parameters }
                func hidden(parameters: Any?) -> Result<Any, Never> { .success(parameters ?? 0) }
            
                public static var namespace: String {
                    "app"
                }

                @MainActor public func dispatch(method: String, parameters: Any?, jsCall: @escaping JavaScriptPlugin.JSCall) async throws -> Any? {
                    switch method {
                    case "hello":
                        self.hello()
                        return nil
                    case "ping":
                        guard let payload = parameters else {
                            throw JSBridgeError.invalidPayload
                        }
                        return try self.handlePing(parameters: payload).get()
                    case "callback":
                        return try await self.handleCallback(parameters: parameters, jsCall: jsCall).get()
                    case "log":
                        self.log(parameters, jsCall: jsCall)
                        return nil
                    case "flush":
                        guard let payload = parameters as? (String) else {
                            throw JSBridgeError.invalidPayload
                        }
                        try await self.flush(payload)
                        return nil
                    case "reset":
                        return self.reset()
                    case "value":
                        return try await self.value(parameters: parameters)
                    default:
                        throw JSBridgeError.unknownMethod(method)
                    }
                }
            }
            
            extension AppPlugin: JavaScriptPlugin {
            }
            """
        )
    }
    
    @Test(arguments: [
        ("", ""),
        (" async", "await "),
        (" throws", "try "),
        (" throws(AppError)", "try "),
        (" async throws", "try await "),
        (" async throws(AppError)", "try await "),
    ])
    func pluginReturnsConcreteValues(signatureEffects: String, callEffects: String) {
        assertExpansion(
            """
            @JSPlugin("app")
            struct AppPlugin {
                @JSMethod("fetch")
                func fetch(to name: String, _ callback: JavaScriptPlugin.JSCall)\(signatureEffects) -> String {
                    name
                }
            }
            """,
            expandedSource: """
            struct AppPlugin {
                @MainActor
                func fetch(to name: String, _ callback: JavaScriptPlugin.JSCall)\(signatureEffects) -> String {
                    name
                }
            
                public static var namespace: String {
                    "app"
                }

                @MainActor public func dispatch(method: String, parameters: Any?, jsCall: @escaping JavaScriptPlugin.JSCall) async throws -> Any? {
                    switch method {
                    case "fetch":
                        guard let payload = parameters as? (String) else {
                            throw JSBridgeError.invalidPayload
                        }
                        return \(callEffects)self.fetch(to: payload, jsCall)
                    default:
                        throw JSBridgeError.unknownMethod(method)
                    }
                }
            }
            
            extension AppPlugin: JavaScriptPlugin {
            }
            """
        )
    }
    
    @Test
    func pluginRejectsDuplicateRoutes() {
        assertExpansion(
            """
            @JSPlugin("app")
            struct AppPlugin {
                @JSMethod("ping")
                func first(parameters: Any?) -> String { "hello" }
                @JSMethod("ping")
                func second(parameters: Any?) -> String { "hello" }
            }
            """,
            expandedSource: """
            struct AppPlugin {
                @MainActor
                func first(parameters: Any?) -> String { "hello" }
                @MainActor
                func second(parameters: Any?) -> String { "hello" }
            }
            
            extension AppPlugin: JavaScriptPlugin {
            }
            """,
            diagnostics: [
                .init(message: "Duplicate JS method: ping", line: 1, column: 1)
            ]
        )
    }
    
    @Test(arguments: [
        ("", "Expected a non-empty string literal"),
        ("ping", "@JSMethod requires an instance method inside @JSPlugin with no arguments or a payload and an optional callback")
    ])
    func methodRejectsInvalidDeclarations(route: String, message: String) {
        assertExpansion(
            """
            @JSMethod("\(route)")
            func first(parameters: Any?) -> String { "hello" }
            """,
            expandedSource: """
            func first(parameters: Any?) -> String { "hello" }
            """,
            diagnostics: [
                .init(message: message, line: 1, column: 1)
            ]
        )
    }

    private func assertExpansion(
        _ source: String,
        expandedSource: String,
        diagnostics: [DiagnosticSpec] = []
    ) {
        assertMacroExpansion(
            source,
            expandedSource: expandedSource,
            diagnostics: diagnostics,
            macroSpecs: [
                "JSPlugin": .init(type: JSPluginMacro.self),
                "JSMethod": .init(type: JSMethodMacro.self),
            ]) { failure in
                let location = failure.location
                Issue.record(Comment(rawValue: failure.message), sourceLocation: SourceLocation(
                    fileID: location.fileID, filePath: location.filePath, line: location.line, column: location.column
                ))
            }
    }
}
