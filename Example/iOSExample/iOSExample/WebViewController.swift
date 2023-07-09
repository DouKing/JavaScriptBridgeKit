//===----------------------------------------------------------*- swift -*-===//
//
// Created by Yikai Wu on 2023/7/8.
// Copyright © 2023 Yikai Wu. All rights reserved.
//
//===----------------------------------------------------------------------===//

import UIKit
import WebKit
import Combine
import Warbler

class WebViewController: UIViewController {
    
    deinit {
        debugPrint("web vc deinit")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.addSubview(self.webView)
        self.webView.publisher(for: \.title)
            .sink { [weak self] title in
                self?.navigationItem.title = title
            }
            .store(in: &self.cancels)
        self.webView.publisher(for: \.estimatedProgress)
            .sink {
                print($0)
            }
            .store(in: &self.cancels)
        
        self.preparJS()
        
        let path = Bundle.main.path(forResource: "index", ofType: "html")!
        let html = try! String(contentsOfFile: path)
        self.webView.loadHTMLString(html, baseURL: nil)
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        self.webView.frame = self.view.bounds
    }
    
    var cancels = Set<AnyCancellable>()

    lazy var webView: WKWebView = {
        let this = WebView()
        return this
    }()
}

class WebView: WKWebView {
    deinit {
        debugPrint("webView deinit")
    }
}

extension WebViewController {
    func preparJS() {
        self.webView.defaultBridge.registerMethod("nslog") { data in
            print("native receive js calling nslog", data ?? "xx")
            return ("native nslog done", nil)
        }
        
        self.webView.defaultBridge.registerMethod("testNativeMethod") { data in
            print("native receive js calling testNativeMethod", data ?? "xx")
            return ("Hello", nil)
        }
        
        let page = self.webView.addBridge(withHandlerName: "Page")
        
        page?.registerMethod("setButtons", handler: { data in
            print("native receive js calling setButtons", data ?? "XX")
            return (true, nil)
        })
    }
}
