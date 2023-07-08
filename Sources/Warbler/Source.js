;(function() {
    if (window.WebViewJavascriptBridge) {
        return;
    }
    
    if (!window.onerror) {
        window.onerror = function (msg, url, line) {
            console.log("WebViewJavascriptBridge: ERROR:" + msg + "@" + url + ":" + line);
        }
    }
    window.WebViewJavascriptBridge = {
        registerHandler: registerHandler,
        callHandler: callHandler,
        _handleMessageFromObjC: _handleMessageFromObjC
    };
    
    var messageHandlers = {};
    
    function registerHandler(handlerName, handler) {
        messageHandlers[handlerName] = handler;
    }
    
    function callHandler(handlerName, data) {
        return _doSend({ handlerName: handlerName, data: data });
    }
    
    function _doSend(message) {
        return window.webkit.messageHandlers.WebViewJavascriptBridge.postMessage(message);
    }
    
    async function _dispatchMessageFromObjC(messageJSON) {
        var message = JSON.parse(messageJSON);        
        var handler = messageHandlers[message.handlerName];
        if (!handler) {
            console.log("WebViewJavascriptBridge: WARNING: no handler for message from ObjC:", message);
            throw new Error(`NO Method ${message.handlerName}`);
        }
        return await handler(message.data);
    }
    
    async function _handleMessageFromObjC(messageJSON) {
        return await _dispatchMessageFromObjC(messageJSON);
    }
})();
