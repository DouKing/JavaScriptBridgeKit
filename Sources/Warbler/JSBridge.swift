//===----------------------------------------------------------*- swift -*-===//
//
// Created by Yikai Wu on 2023/6/28.
// Copyright © 2023 Yikai Wu. All rights reserved.
//
//===----------------------------------------------------------------------===//

import WebKit

@MainActor
public class JSBridge: NSObject {
    public typealias Handler = (Any?) async -> (Any?, String?)
    public typealias Message = [String: Any]
    
    public let handlerName: String
    public private(set) weak var webView: WKWebView?
    
    public var didReceiveMessage: ((Any) -> Void)?
    
    private var methodHandlers: [String: Handler] = [:]
    
    public init(handlerName: String, webView: WKWebView) {
        self.handlerName = handlerName
        self.webView = webView
        super.init()
        
        self.prepareJS()
    }
    
    isolated deinit {
        self.webView?.configuration.userContentController.removeScriptMessageHandler(forName: self.handlerName, contentWorld: .page)
    }
}

extension JSBridge {
    public func registerMethod(_ methodName: String, handler: @escaping Handler) {
        if methodName.isEmpty { return }
        self.methodHandlers[methodName] = handler
    }
    
    public func removeMethod(_ methodName: String) {
        self.methodHandlers.removeValue(forKey: methodName)
    }
    
    public func callJavaScriptMethod(_ methodName: String, parameters: Any?) async throws -> Any? {
        if methodName.isEmpty {
            throw NSError(domain: "", code: -1)
        }
        
        var message: Message = [
            MessageKey.name.rawValue: methodName
        ]
        if let parameters {
            message[MessageKey.data.rawValue] = parameters
        }

        let jsonString = self.formatMessage(message)
        let js = "\(self.handlerName)._handleMessageFromWebView('\(jsonString)');"
        return try await self.webView?.evaluateJavaScript(js)
    }
}

extension JSBridge {
    private func prepareJS() {
        self.addJS(preprocessorJSCode(bridgeName: self.handlerName), forMainFrameOnly: false)
        
        if let userContentController = self.webView?.configuration.userContentController {
            userContentController.removeScriptMessageHandler(forName: self.handlerName)
            userContentController.addScriptMessageHandler(JSMessageHandler(delegate: self), contentWorld: .page, name: self.handlerName)
        }
    }
    
    private func addJS(_ js: String, forMainFrameOnly flag: Bool) {
        if js.isEmpty { return }
        let userScript = WKUserScript(source: ";\(js);", injectionTime: .atDocumentStart, forMainFrameOnly: flag)
        self.webView?.configuration.userContentController.addUserScript(userScript)
    }
    
    private func formatMessage(_ message: Message) -> String {
        if JSONSerialization.isValidJSONObject(message),
           let data = try? JSONSerialization.data(withJSONObject: message, options: .withoutEscapingSlashes),
           let content = String(data: data, encoding: .utf8) {
           return content
        } else {
            return message.description
        }
    }
}

// MARK: - WKScriptMessageHandlerWithReply

@MainActor
protocol JSMessageHandlerDelegate: NSObjectProtocol {
    func jsMessageHandler(_ jsMessageHandler: JSMessageHandler, userContentController: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?)
}

@MainActor
final class JSMessageHandler: NSObject, WKScriptMessageHandlerWithReply {
    weak var delegate: JSMessageHandlerDelegate?
    
    init(delegate: JSMessageHandlerDelegate? = nil) {
        self.delegate = delegate
    }
    
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard let delegate else {
            return (nil, nil)
        }
        return await delegate.jsMessageHandler(self, userContentController: userContentController, didReceive: message)
    }
}

extension JSBridge: JSMessageHandlerDelegate {
    func jsMessageHandler(
        _ jsMessageHandler: JSMessageHandler, userContentController: WKUserContentController, didReceive message: WKScriptMessage
    ) async -> (Any?, String?) {
        let (name, body) = (message.name, message.body)
        
        guard name == self.handlerName else { return (nil, nil) }
        self.didReceiveMessage?(message.body)
        
        guard let info = body as? Message,
              let method = info[MessageKey.name.rawValue] as? String
        else {
            return (nil, nil)
        }
        
        let handler = self.methodHandlers[method]
        guard let handler else {
            return (nil, "NO Implementation \(method)")
        }
        
        return await handler(info[MessageKey.data.rawValue])
    }
}

// MARK: -

private enum MessageKey: String {
    case name = "handlerName"
    case data = "data"
}
