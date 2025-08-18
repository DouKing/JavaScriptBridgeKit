//===----------------------------------------------------------*- swift -*-===//
//
// Created by Yikai Wu on 2023/6/28.
// Copyright © 2023 Yikai Wu. All rights reserved.
//
//===----------------------------------------------------------------------===//

import Foundation

func preprocessorJSCode(bridgeName: String) -> String {
    return """
;(function() {
    if (window.\(bridgeName)) {
        return;
    }
    
    if (!window.onerror) {
        window.onerror = function (msg, url, line) {
            console.log("\(bridgeName): ERROR:" + msg + "@" + url + ":" + line);
        }
    }
    window.\(bridgeName) = {
        registerHandler: registerHandler,
        callHandler: callHandler,
        _handleMessageFromWebView: _handleMessageFromWebView
    };
    
    var messageHandlers = {};
    
    function registerHandler(handlerName, handler) {
        messageHandlers[handlerName] = handler;
    }
    
    function callHandler(handlerName, data) {
        return _doSend({ handlerName: handlerName, data: data });
    }
    
    function _doSend(message) {
        return window.webkit.messageHandlers.\(bridgeName).postMessage(message);
    }
    
    async function _dispatchMessageFromWebView(messageJSON) {
        var message = JSON.parse(messageJSON);
        var handler = messageHandlers[message.handlerName];
        if (!handler) {
            console.log("\(bridgeName): WARNING: no handler for message from ObjC:", message);
            throw new Error(`NO Method ${message.handlerName}`);
        }
        return await handler(message.data);
    }
    
    async function _handleMessageFromWebView(messageJSON) {
        return await _dispatchMessageFromWebView(messageJSON);
    }
})();
"""
}
