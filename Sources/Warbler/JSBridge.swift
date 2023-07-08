//===----------------------------------------------------------*- swift -*-===//
//
// Created by Yikai Wu on 2023/6/28.
// Copyright © 2023 Yikai Wu. All rights reserved.
//
//===----------------------------------------------------------------------===//

import WebKit

public class JSBridge: NSObject {
    public typealias Response = (Any?) -> Void
    public typealias Handler = (Any?, Response?) -> Void
    public typealias Message = [String: Any]
    private typealias Reply = (Any?, String?) -> Void
    
    public let handlerName: String
    public private(set) weak var webView: WKWebView!
    
    public var didReceiveMessage: ((Any) -> Void)?
    
    private var methodHandlers: [String: Handler] = [:]
    private var jsResponseHandlers: [String: Response] = [:]
    
    public init(handlerName: String, webView: WKWebView!) {
        self.handlerName = handlerName
        self.webView = webView
        super.init()
        
        self.prepareJS()
    }
    
    public func registerMethod(_ methodName: String, handler: @escaping Handler) {
        if methodName.isEmpty { return }
        self.methodHandlers[methodName] = handler
    }
    
    public func removeMethod(_ methodName: String) {
        self.methodHandlers.removeValue(forKey: methodName)
    }
    
    public func callMethod(_ methodName: String, parameters: Any?, responseHandler: Response? = nil) {
        if methodName.isEmpty { return }
        
        var message: Message = [:]
        
        if let responseHandler {
            gCallbackUniqueId += 1
            let callbackId = "cb_\(gCallbackUniqueId)_\(Int(Date.timeIntervalSinceReferenceDate * 1000))"
            self.jsResponseHandlers[callbackId] = responseHandler
            message[MessageKey.callbackId.rawValue] = callbackId
        }
        
        message[MessageKey.name.rawValue] = methodName
        self.dispatchMessage(message)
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
        var formatted = ""
        
        if JSONSerialization.isValidJSONObject(message),
           let data = try? JSONSerialization.data(withJSONObject: message, options: .init(rawValue: 0)),
           let content = String(data: data, encoding: .utf8) {
           formatted = content
        } else {
            formatted = message.description
        }
        
        formatted = formatted.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\'", with: "\\\'")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
//            .replacingOccurrences(of: "\f", with: "\\f")
//            .replacingOccurrences(of: "\u2028", with: "\\u2028")
//            .replacingOccurrences(of: "\u2029", with: "\\u2029")
        
        return formatted
    }
    
    private func evaluateJavaScript(_ js: String) {
        let task = {
            self.webView.evaluateJavaScript(js) { [weak self] _, error in
                if error != nil {
                    self?.webView.reload()
                }
            }
        }
        if Thread.current.isMainThread {
            task()
        } else {
            DispatchQueue.main.async {
                task()
            }
        }
    }
}

// MARK: - Messages

extension JSBridge {
    private func dispatchMessage(_ message: Message) {
        let jsonString = self.formatMessage(message)
        let js = "\(self.handlerName)._handleMessageFromObjC('\(jsonString)');"
        self.evaluateJavaScript(js)
    }
    
    private func flushReceivedMessage(_ message: Message) {
        // js response
        if let responseId = message[MessageKey.responseId.rawValue] as? String {
            let responseCallback = self.jsResponseHandlers[responseId]
            responseCallback?(message[MessageKey.response.rawValue])
            self.jsResponseHandlers.removeValue(forKey: responseId)
            return
        }
        
        // js call
        
        let response: Response
        if let callbackId = message[MessageKey.callbackId.rawValue] as? String {
            response = { responseData in
                self.dispatchMessage([
                    MessageKey.responseId.rawValue: callbackId,
                    MessageKey.response.rawValue: responseData ?? NSNull()
                ])
            }
        } else {
            response = { responseData in
                if let replyHandler = message[MessageKey.reply.rawValue] as? Reply {
                    replyHandler(responseData, nil)
                } else if let resolveId = message[MessageKey.resolveId.rawValue] as? String {
                    self.dispatchMessage([
                        MessageKey.responseId.rawValue: resolveId,
                        MessageKey.response.rawValue: responseData ?? NSNull()
                    ])
                }
            }
        }
        
        guard let handlerName = message[MessageKey.name.rawValue] as? String,
            let handler = self.methodHandlers[handlerName] else {
            response(nil)
            return
        }
        handler(message[MessageKey.data.rawValue], response)
    }
}

extension JSBridge: WKScriptMessageHandlerWithReply {
    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.name == self.handlerName else { return }
        self.didReceiveMessage?(message.body)
        
        guard var info = message.body as? Message else {
            return
        }
        info[MessageKey.reply.rawValue] = replyHandler
        self.flushReceivedMessage(info)
    }
}

// MARK: -

private enum MessageKey: String {
    case name = "kSTMMessageParameterNameKey"
    case data = "data"
    case response = "responseData"
    case callbackId = "callbackId"
    case responseId = "responseId"
    case resolveId = "resolveId"
    case reply = "kSTMMessageParameterReplyKey"
}

private var gCallbackUniqueId = 0
