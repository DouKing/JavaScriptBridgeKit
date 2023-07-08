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
        disableJavscriptAlertBoxSafetyTimeout: disableJavscriptAlertBoxSafetyTimeout,
        _handleMessageFromObjC: _handleMessageFromObjC
    };
    
    var messageHandlers = {};
    
    var responseCallbacks = {};
    var uniqueId = 1;
    var dispatchMessagesWithTimeoutSafety = true;
    
    function registerHandler(handlerName, handler) {
        messageHandlers[handlerName] = handler;
    }
    
    function callHandler(handlerName, data, responseCallback) {
        if (arguments.length == 2 && typeof data == 'function') {
            responseCallback = data;
            data = null;
        }
        return _doSend({ handlerName: handlerName, data: data }, responseCallback);
    }
    
    function disableJavscriptAlertBoxSafetyTimeout() {
        dispatchMessagesWithTimeoutSafety = false;
    }
    
    function _doSend(message, responseCallback) {
        if (responseCallback) {
            var callbackId = 'cb_' + (uniqueId++) + '_' + new Date().getTime();
            responseCallbacks[callbackId] = responseCallback;
            message['callbackId'] = callbackId;
            window.webkit.messageHandlers.\(bridgeName).postMessage(message);
        } else {
            var promise = new Promise((resolve, reject) => {
                var callbackId = 'cb_' + (uniqueId++) + '_' + new Date().getTime();
                responseCallbacks[callbackId] = resolve;
                message['resolveId'] = callbackId;
                
                var p = window.webkit.messageHandlers.\(bridgeName).postMessage(message);
                if (p instanceof Promise) {
                    p.then(result => resolve(result), error => reject(error));
                    delete responseCallbacks[callbackId];
                    delete message['resolveId'];
                }
            });
            return promise;
        }
    }
    
    function _dispatchMessageFromObjC(messageJSON) {
        if (dispatchMessagesWithTimeoutSafety) {
            setTimeout(_doDispatchMessageFromObjC);
        } else {
            _doDispatchMessageFromObjC();
        }
        
        function _doDispatchMessageFromObjC() {
            var message = JSON.parse(messageJSON);
            var messageHandler;
            var responseCallback;
            
            if (message.responseId) {
                responseCallback = responseCallbacks[message.responseId];
                if (!responseCallback) {
                    return;
                }
                responseCallback(message.responseData);
                delete responseCallbacks[message.responseId];
            } else {
                if (message.callbackId) {
                    var callbackResponseId = message.callbackId;
                    responseCallback = function (responseData) {
                        _doSend({ handlerName: message.handlerName, responseId: callbackResponseId, responseData: responseData });
                    };
                }
                
                var handler = messageHandlers[message.handlerName];
                if (!handler) {
                    console.log("\(bridgeName): WARNING: no handler for message from ObjC:", message);
                } else {
                    handler(message.data, responseCallback);
                }
            }
        }
    }
    
    function _handleMessageFromObjC(messageJSON) {
        _dispatchMessageFromObjC(messageJSON);
    }
    
    registerHandler("_disableJavascriptAlertBoxSafetyTimeout", disableJavscriptAlertBoxSafetyTimeout);
})();
"""
}
