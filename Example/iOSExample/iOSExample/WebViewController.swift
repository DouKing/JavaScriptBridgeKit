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
        this.isInspectable = true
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
        
        page?.registerMethod("setButtons", handler: { [weak self, weak page] message in
            print("native receive js calling setButtons", message ?? "XX")

            guard let json = message as? [String: Any],
                  let callback = json["callback"] as? String,
                  let buttons = json["data"] as? [[String: String]]
            else {
                return (false, "parameters not correct")
            }
            
            self?.navigationItem.rightBarButtonItems = buttons.enumerated().map({ (index, info) in
                let title = info["title", default: "unknown"]
                return UIBarButtonItem(title: title, primaryAction: UIAction(handler: { _ in
                    Task {
                        try? await page?.callJavaScriptMethod(callback, parameters: index)
                    }
                }))
            })
            
            return (true, nil)
        })
    }
}
