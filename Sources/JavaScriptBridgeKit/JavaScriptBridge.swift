//===----------------------------------------------------------*- Swift -*-===//
//
// Created by DouKing on 2026/11/22.
// Copyright © 2026 DouKing. All rights reserved.
//
//===----------------------------------------------------------------------===//

import WebKit
import Foundation

@MainActor
@dynamicMemberLookup
public protocol JavaScriptBridge {
    associatedtype T: JavaScriptMethods
    
    func registerPlugin<Plugin: JavaScriptPlugin>(_ plugin: Plugin) throws
    func unregisterPlugin(name: String)
    func unregisterAllPlugins()
    
    subscript(dynamicMember namespace: String) -> T { get }
}

@MainActor
@dynamicMemberLookup
public protocol JavaScriptMethods {
    var invoke: JavaScriptPlugin.JSCall { get }
}

extension JavaScriptMethods {
    public subscript(dynamicMember method: String) -> @MainActor (Any?) async throws -> Any? {
        { [invoke] parameters in
            try await invoke(method, parameters)
        }
    }
}

public enum JSBridgeError: LocalizedError, Equatable {
    case unknownMethod(String)
    case duplicateNamespace(String)
    case invalidNamespace(String)
    case unregisteredNamespace(String)
    case unavailable
    case invalidPayload
    
    public var errorDescription: String? {
        switch self {
        case .unknownMethod(let method):
            "Unknown method: \(method)"
        case .duplicateNamespace(let name):
            "Already registered: \(name)"
        case .invalidNamespace(let name):
            "Invalid namespace: \(name)"
        case .unregisteredNamespace(let name):
            "Not registered: \(name)"
        case .unavailable:
            "The bridge or web view is no longer available"
        case .invalidPayload:
            "Expected a JSON-compatible value"
        }
    }
}


@MainActor
public final class JSBridge: JavaScriptBridge {
    fileprivate weak var webView: WKWebView?
    private var registeredNamespaces: Set<String> = []
    
    public init(webView: WKWebView) {
        self.webView = webView
        webView.configuration
            .userContentController.addUserScript(
                WKUserScript(source: Self.bridgeSource, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page)
            )
    }
    
    public func registerPlugin<Plugin: JavaScriptPlugin>(_ plugin: Plugin) throws {
        let name = Plugin.namespace
        let isValidNamespace = if #available(iOS 16.0, macOS 13.0, *) {
            name.wholeMatch(of: /[A-Za-z_][A-Za-z0-9_]*/.matchingSemantics(.unicodeScalar)) != nil
        } else {
            name.range(of: #"\A[A-Za-z_][A-Za-z0-9_]*\z"#, options: .regularExpression) != nil
        }
        guard isValidNamespace else {
            throw JSBridgeError.invalidNamespace(name)
        }
        guard let webView else {
            throw JSBridgeError.unavailable
        }
        guard !registeredNamespaces.contains(name) else {
            throw JSBridgeError.duplicateNamespace(name)
        }
        let handler = JSMessageHandler(bridge: self, plugin: plugin)
        webView.configuration.userContentController.addScriptMessageHandler(handler, contentWorld: .page, name: name)
        registeredNamespaces.insert(name)
    }
    
    public func unregisterPlugin(name: String) {
        registeredNamespaces.remove(name)
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: name, contentWorld: .page)
    }
    
    public func unregisterAllPlugins() {
        for name in registeredNamespaces {
            unregisterPlugin(name: name)
        }
    }
    
    public subscript(dynamicMember namespace: String) -> some JavaScriptMethods {
        JSMethods { [weak self] method, parameters in
            guard let self else {
                throw JSBridgeError.unavailable
            }
            return try await self.callJS(method: method, in: namespace, parameters: parameters)
        }
    }
    
    isolated deinit {
        unregisterAllPlugins()
    }
}

extension JSBridge {
    private func callJS(method: String, in namespace: String, parameters: Any? = nil) async throws -> Any? {
        guard let webView else {
            throw JSBridgeError.unavailable
        }
        guard registeredNamespaces.contains(namespace) else {
            throw JSBridgeError.unregisteredNamespace(namespace)
        }
        let payload = parameters ?? NSNull()
        guard JSONSerialization.isValidJSONObject([payload]) else {
            throw JSBridgeError.invalidPayload
        }
        return try await webView.callAsyncJavaScript(
            "return await window.NativeBridge[namespace].invokeMethod(method, parameters);",
            arguments: ["namespace": namespace, "method": method, "parameters": payload],
            in: nil,
            contentWorld: .page
        )
    }
    
    private static let bridgeSource: String = {
        guard let url = Bundle.module.url(forResource: "BridgeSource", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            preconditionFailure("Missing or unreadable bundled BridgeSource.js")
        }
        return source
    }()
}

extension JSBridge {
    @MainActor
    struct JSMethods: JavaScriptMethods {
        let invoke: JavaScriptPlugin.JSCall
    }
}

extension JSBridge {
    @MainActor
    private final class JSMessageHandler<Plugin: JavaScriptPlugin>: NSObject, WKScriptMessageHandlerWithReply {
        private weak var bridge: JSBridge?
        private let plugin: Plugin
        
        init(bridge: JSBridge?, plugin: Plugin) {
            self.bridge = bridge
            self.plugin = plugin
        }
        
        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) async -> (Any?, String?) {
            guard let bridge,
                  let webView = bridge.webView,
                  message.webView == webView,
                  message.frameInfo.isMainFrame,
                  plugin.allowsMessage(message.frameInfo)
            else {
                return (nil, "Message source not allowed")
            }
            
            guard let body = message.body as? [String: Any], let method = body["method"] as? String else {
                return (nil, "Expected a method name")
            }
            
            let parameters: Any? = body["parameters"].flatMap { $0 is NSNull ? nil : $0 }
            if let parameters, !JSONSerialization.isValidJSONObject([parameters]) {
                return (nil, JSBridgeError.invalidPayload.localizedDescription)
            }
            
            let jsCall = bridge[dynamicMember: message.name].invoke
            do {
                let result = try await plugin.dispatch(method: method, parameters: parameters, jsCall: jsCall) ?? NSNull()
                guard JSONSerialization.isValidJSONObject([result]) else {
                    throw JSBridgeError.invalidPayload
                }
                return (result, nil)
            } catch {
                debugPrint(error.localizedDescription)
                return (nil, error.localizedDescription)
            }
        }
    }
}
