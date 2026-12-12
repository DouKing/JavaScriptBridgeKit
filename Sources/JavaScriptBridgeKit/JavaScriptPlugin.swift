//===----------------------------------------------------------*- Swift -*-===//
//
// Created by DouKing on 2026/11/22.
// Copyright © 2026 DouKing. All rights reserved.
//
//===----------------------------------------------------------------------===//

import WebKit

@attached(member, names: named(namespace), named(dispatch))
@attached(memberAttribute)
@attached(extension, conformances: JavaScriptPlugin)
public macro JSPlugin(_ name: String) = #externalMacro(module: "JavaScriptBridgeMacros", type: "JSPluginMacro")

@attached(peer)
public macro JSMethod(_ name: String) = #externalMacro(module: "JavaScriptBridgeMacros", type: "JSMethodMacro")

@MainActor
public protocol JavaScriptPlugin {
    typealias JSCall = @MainActor (_ method: String, _ parameters: Any?) async throws -> Any?
    
    static var namespace: String { get }
    func allowsMessage(_ frameInfo: WKFrameInfo) -> Bool
    func dispatch(method: String, parameters: Any?, jsCall: @escaping JSCall) async throws -> Any?
}

extension JavaScriptPlugin {
    public func allowsMessage(_ frameInfo: WKFrameInfo) -> Bool {
        true
    }
}
