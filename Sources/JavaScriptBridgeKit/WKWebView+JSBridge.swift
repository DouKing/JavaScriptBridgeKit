//===----------------------------------------------------------*- swift -*-===//
//
// Created by Yikai Wu on 2023/6/28.
// Copyright © 2023 Yikai Wu. All rights reserved.
//
//===----------------------------------------------------------------------===//

import WebKit
import ObjectiveC

extension WKWebView {
    @MainActor
    private struct AssociatedKeys {
        static var Bridge: UInt8 = 0
    }
    
    public var jsBridge: some JavaScriptBridge {
        if let bridge = objc_getAssociatedObject(self, &AssociatedKeys.Bridge) as? JSBridge {
            return bridge
        }
        
        let bridge = JSBridge(webView: self)
        objc_setAssociatedObject(
            self,
            &AssociatedKeys.Bridge,
            bridge,
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
        return bridge
    }
}
