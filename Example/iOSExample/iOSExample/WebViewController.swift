//===----------------------------------------------------------*- swift -*-===//
//
// Created by Yikai Wu on 2023/7/8.
// Copyright © 2023 Yikai Wu. All rights reserved.
//
//===----------------------------------------------------------------------===//

import UIKit
import WebKit
import Combine
import JavaScriptBridgeKit

class WebViewController: UIViewController {
    
    deinit {
        debugPrint("web vc deinit")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.addSubview(self.webView)
        self.view.addSubview(self.testingButton)
        NSLayoutConstraint.activate([
            self.webView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.webView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.webView.topAnchor.constraint(equalTo: self.view.topAnchor),
            self.webView.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),
            
            self.testingButton.bottomAnchor.constraint(equalTo: self.view.bottomAnchor, constant: -100),
            self.testingButton.centerXAnchor.constraint(equalTo: self.view.centerXAnchor),
        ])
        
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

    var cancels = Set<AnyCancellable>()

    lazy var webView: WKWebView = {
        let this = WebView()
        this.translatesAutoresizingMaskIntoConstraints = false
        this.isInspectable = true
        return this
    }()
    
    lazy var testingButton: UIButton = {
        let this = UIButton(type: .system)
        this.translatesAutoresizingMaskIntoConstraints = false
        this.setTitle("Call JS method", for: .normal)
        this.addTarget(self, action: #selector(testingCallJS), for: .touchUpInside)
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
        try! self.webView.jsBridge.registerPlugin(AppInfo())
        try! self.webView.jsBridge.registerPlugin(Page(viewController: self))
    }
    
    @objc
    func testingCallJS() {
        Task {
            if let value = try? await self.webView.jsBridge.appInfo.log("a testing message") {
                print("got js response:", value)
            }
        }
    }
}

enum AppPluginError: LocalizedError {
    case invalidParameters
}

@JSPlugin("appInfo")
struct AppInfo {
    @JSMethod("nslog")
    func nslog(parameters: Any) {
        print("native receive js calling nslog", parameters)
    }
    
    @JSMethod("hello")
    func hello(parameters: String) -> String {
        print("native receive js calling hello", parameters)
        return "Hello \(parameters)!"
    }
}

@JSPlugin("page")
class Page {
    weak var viewController: UIViewController?
    
    init(viewController: UIViewController) {
        self.viewController = viewController
    }
    
    @JSMethod("setButtons")
    func setButtons(parameters: [String: Any], jsCall: @escaping JSCall) throws {
        print("native receive js calling setButtons", parameters)
        
        guard let callback = parameters["callback"] as? String,
              let buttons = parameters["data"] as? [[String: String]]
        else {
            throw AppPluginError.invalidParameters
        }
        
        self.viewController?.navigationItem.rightBarButtonItems = buttons.enumerated().map({ (index, info) in
            let title = info["title", default: "unknown"]
            return UIBarButtonItem(title: title, primaryAction: UIAction(handler: { _ in
                Task {
                    try? await jsCall(callback, index)
                }
            }))
        })
    }
}
