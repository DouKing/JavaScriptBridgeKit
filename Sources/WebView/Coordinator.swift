//===----------------------------------------------------------*- swift -*-===//
//
// Created by Yikai Wu on 2023/7/17.
// Copyright © 2023 Yikai Wu. All rights reserved.
//
//===----------------------------------------------------------------------===//

import WebKit

class Coordinator: NSObject, WKNavigationDelegate {
    let parent: WebView
    
    init(_ webView: WebView) {
        self.parent = webView
    }
}
