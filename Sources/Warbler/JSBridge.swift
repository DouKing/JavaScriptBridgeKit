//===----------------------------------------------------------*- swift -*-===//
//
// Created by Yikai Wu on 2023/6/28.
// Copyright © 2023 Yikai Wu. All rights reserved.
//
//===----------------------------------------------------------------------===//

import WebKit

public class JSBridge: NSObject {
    public typealias Handler = (Any?) async -> (Any?, String?)
    public typealias Message = [String: Any]
    
    public let handlerName: String
    public private(set) weak var webView: WKWebView!
    
    public var didReceiveMessage: ((Any) -> Void)?
    
    private var methodHandlers: [String: Handler] = [:]
    private let queue = DispatchQueue(label: "com.warbler.jsbridge")
    
    public init(handlerName: String, webView: WKWebView!) {
        self.handlerName = handlerName
        self.webView = webView
        super.init()
        
        self.prepareJS()
    }
}

extension JSBridge {
    public func registerMethod(_ methodName: String, handler: @escaping Handler) {
        if methodName.isEmpty { return }
        self.queue.sync {
            self.methodHandlers[methodName] = handler
        }
    }
    
    public func removeMethod(_ methodName: String) {
        self.queue.sync {
            _ = self.methodHandlers.removeValue(forKey: methodName)
        }
    }
    
    public func callMethod(_ methodName: String, parameters: Any?) async throws -> Any? {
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
        return try await self.webView.evaluateJavaScript(js)
    }
}

extension JSBridge {
    private func prepareJS() {
        self.addJS(preprocessorJSCode(bridgeName: self.handlerName), forMainFrameOnly: false)
    }
    
    private func addJS(_ js: String, forMainFrameOnly flag: Bool) {
        if js.isEmpty { return }
        let userScript = WKUserScript(source: ";\(js);", injectionTime: .atDocumentStart, forMainFrameOnly: flag)
        self.webView.configuration.userContentController.addUserScript(userScript)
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

extension JSBridge: WKScriptMessageHandlerWithReply {
    public func userContentController(
        _ userContentController: WKUserContentController, didReceive message: WKScriptMessage
    ) async -> (Any?, String?) {
        let (name, body) = await MainActor.run {
            return (message.name, message.body)
        }
        
        guard name == self.handlerName else { return (nil, nil) }
        self.didReceiveMessage?(message.body)
        
        guard let info = body as? Message,
              let method = info[MessageKey.name.rawValue] as? String
        else {
            return (nil, nil)
        }
        
        let handler = self.queue.sync { self.methodHandlers[method] }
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
