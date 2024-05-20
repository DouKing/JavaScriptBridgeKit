//===----------------------------------------------------------*- swift -*-===//
//
// Created by Yikai Wu on 2023/6/28.
// Copyright © 2023 Yikai Wu. All rights reserved.
//
//===----------------------------------------------------------------------===//

import WebKit

extension WKWebView {
    private struct AssociatedKeys {
        static var DefaultBridge = "kDefaultBridge"
        static var Bridges = "kBridges"
    }
    
    private(set) static var defaultBridgeName = "JSBridge"
    
    public var bridges: [JSBridge] {
        get {
            if let array = objc_getAssociatedObject(self, AssociatedKeys.Bridges) as? [JSBridge] {
                return array
            }
            
            let array: [JSBridge] = []
            self.bridges = array
            return array
        }
        set {
            objc_setAssociatedObject(
                self,
                AssociatedKeys.Bridges,
                newValue,
                .OBJC_ASSOCIATION_RETAIN_NONATOMIC
            )
        }
    }
    
    public var defaultBridge: JSBridge {
        if let bridge = objc_getAssociatedObject(self, AssociatedKeys.DefaultBridge) as? JSBridge {
            return bridge
        }

        let bridge = self.addBridge(withHandlerName: WKWebView.defaultBridgeName)!
        objc_setAssociatedObject(
            self,
            AssociatedKeys.DefaultBridge,
            bridge,
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
        return bridge
    }
    
    public func removeBridge(_ bridge: JSBridge) {
        self.removeBridge(withHandlerName: bridge.handlerName)
    }
    
    public func removeBridge(withHandlerName handlerName: String) {
        let userContentController = self.configuration.userContentController
        userContentController.removeScriptMessageHandler(forName: handlerName)
        
        self.bridges.removeAll(where: { $0.handlerName == handlerName })
    }
    
    public func addBridge(_ bridge: JSBridge) {
        let userContentController = self.configuration.userContentController
        userContentController.removeScriptMessageHandler(forName: bridge.handlerName)
        userContentController.addScriptMessageHandler(bridge, contentWorld: .page, name: bridge.handlerName)
        
        self.bridges.append(bridge)
    }
    
    public func addBridge(withHandlerName handlerName: String) -> JSBridge? {
        if handlerName.isEmpty { return nil }
        let bridge = JSBridge(handlerName: handlerName, webView: self)
        self.addBridge(bridge)
        return bridge
    }
}
