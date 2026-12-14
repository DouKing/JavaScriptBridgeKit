//===----------------------------------------------------------*- Swift -*-===//
//
// Created by DouKing on 2026/12/6.
// Copyright © 2026 DouKing. All rights reserved.
//
//===----------------------------------------------------------------------===//

import Testing
import Foundation
import JavaScriptBridgeKit
import WebKit

enum AppError: LocalizedError {
    case rejected
    var errorDescription: String? { "Ping rejected" }
}

@JSPlugin("app")
final class AppPlugin {
    private(set) var lastLog: String?
    private(set) var helloCalls = 0
    
    @JSMethod("hello")
    func hello() {
        helloCalls += 1
        print("hello")
    }
    
    @JSMethod("nslog")
    func nslog(_ parameters: Any?, jsCall: JavaScriptPlugin.JSCall) {
        lastLog = parameters as? String
    }
    
    @JSMethod("ping")
    func ping(parameters: Any?) async throws(AppError) -> Any? {
        guard let value = parameters as? Int else {
            throw .rejected
        }
        return value
    }
    
    @JSMethod("isMissing")
    func isMissing(parameters: Any?) -> Bool {
        parameters == nil
    }
    
    @JSMethod("sayHello")
    func sayHello(to name: String, using callback: JavaScriptPlugin.JSCall) async throws -> Any? {
        try await callback("log", "Hello, \(name)!")
    }
    
    @JSMethod("fetch")
    func fetch(parameters: Any?) async -> String {
        "hello"
    }
    
    @JSMethod("noResult")
    func noResult(_ parameters: Any) -> Result<Any?, AppError> {
        .success(nil)
    }
    
    @MainActor
    @JSMethod("sendCallback")
    func sendCallback(parameters: Any?, jsCall: JavaScriptPlugin.JSCall) async -> Result<Any?, AppError> {
        do {
            return .success(try await jsCall("pluginCallback", parameters))
        } catch {
            return .failure(.rejected)
        }
    }    
}

@MainActor
struct JavaScriptPluginTests {
    @Test
    func dispatch() async throws {
        let plugin = AppPlugin()
        let jsCall: JavaScriptPlugin.JSCall = { _, _ in nil }
        #expect(AppPlugin.namespace == "app")
        
        let pong = try await plugin.dispatch(method: "ping", parameters: 123, jsCall: jsCall)
        #expect(pong as? Int == 123)
        
        let isMissing = try await plugin.dispatch(method: "isMissing", parameters: nil, jsCall: jsCall)
        #expect(isMissing as? Bool == true)
        
        let emptyResult = try await plugin.dispatch(method: "noResult", parameters: 1, jsCall: jsCall)
        #expect(emptyResult == nil)
        
        await #expect(throws: AppError.rejected) {
            _ = try await plugin.dispatch(method: "ping", parameters: "invalid", jsCall: jsCall)
        }
        
        await #expect {
            _ = try await plugin.dispatch(method: "hidden", parameters: 123, jsCall: jsCall)
        } throws: { error in
            guard case JSBridgeError.unknownMethod("hidden") = error else {
                return false
            }
            return true
        }
    }
    
    @Test
    func dispatchesCustomArgumentLabels() async throws {
        let plugin = AppPlugin()
        let callback: JavaScriptPlugin.JSCall = { method, payload in
            #expect(method == "log")
            return payload
        }
        let greeting = try await plugin.dispatch(method: "sayHello", parameters: "Ada", jsCall: callback)
        #expect(greeting as? String == "Hello, Ada!")
        
        await #expect {
            _ = try await plugin.dispatch(method: "sayHello", parameters: 123, jsCall: callback)
        } throws: { error in
            guard case JSBridgeError.invalidPayload = error else {
                return false
            }
            return true
        }
    }
    
    @Test
    func webKitRoundTrip() async throws {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let bridge = JSBridge(webView: webView)
        let plugin = AppPlugin()
        try bridge.registerPlugin(plugin)
        #expect {
            try bridge.registerPlugin(plugin)
        } throws: { error in
            guard case JSBridgeError.duplicateNamespace("app") = error else { return false }
            return true
        }
        
        try await NavigationObserver().load(
            """
            <script>
                NativeBridge.app.registerPlugin({
                    'log': async ({ id }) => id,
                    checkNull(parameters) { return parameters === null; }
                });
            </script>
            """,
            in: webView
        )
        
        let helloResult = try await webView.callAsyncJavaScript(
            "return (await NativeBridge.app.hello()) === null",
            contentWorld: .page
        )
        #expect(helloResult as? Bool == true)
        #expect(plugin.helloCalls == 1)
        
        let pong = try await webView.callAsyncJavaScript(
            "return await NativeBridge.app.ping(123);",
            contentWorld: .page
        )
        #expect(pong as? Int == 123)
        
        let pingError = try await webView.callAsyncJavaScript(
            "try { await NativeBridge.app.ping('invalid'); return null; } catch (error) { return String(error) }",
            contentWorld: .page
        )
        #expect((pingError as? String)?.contains("Ping rejected") == true)
        
        let fetched = try await webView.callAsyncJavaScript(
            "return await NativeBridge.app.fetch();",
            contentWorld: .page
        )
        #expect(fetched as? String == "hello")
        
        let missingParameters = try await webView.callAsyncJavaScript(
            """
            return [
                await NativeBridge.app.isMissing(),
                await NativeBridge.app.isMissing(null),
                await NativeBridge.app.isMissing(123)
            ];
            """,
            contentWorld: .page
        )
        #expect(missingParameters as? [Bool] == [true, true, false])
        
        let returnedNull = try await webView.callAsyncJavaScript(
            "return (await NativeBridge.app.noResult(1)) === null",
            contentWorld: .page
        )
        #expect(returnedNull as? Bool == true)
        
        let voidResult = try await webView.callAsyncJavaScript(
            "return (await NativeBridge.app.nslog('from JavaScript')) === null",
            contentWorld: .page
        )
        #expect(voidResult as? Bool == true)
        #expect(plugin.lastLog == "from JavaScript")
        
        let callbackResult = try await webView.callAsyncJavaScript(
            """
            NativeBridge.app.registerMethod('pluginCallback', async payload => {
                if (payload === null) throw new Error('Rejected callback');
                return `JS received: ${payload}`;
            });
            return await NativeBridge.app.sendCallback('from plugin');
            """,
            contentWorld: .page
        )
        #expect(callbackResult as? String == "JS received: from plugin")
        
        let callbackRejected = try await webView.callAsyncJavaScript(
            "try { await NativeBridge.app.sendCallback(null); return false; } catch (_) { return true; }",
            contentWorld: .page
        )
        #expect(callbackRejected as? Bool == true)
        
        let fallback = try await webView.callAsyncJavaScript(
            "return await (await NativeBridge.app).callMethod('ping', 456);",
            contentWorld: .page
        )
        #expect(fallback as? Int == 456)
        
        let log = bridge.app.log
        let logged = try await log(["id": "'\"\\\n123"])
        #expect(logged as? String == "'\"\\\n123")
        
        let sawNull = try await bridge.app.checkNull(nil)
        #expect(sawNull as? Bool == true)
        
        await #expect {
            _ = try await bridge.app.missing(nil)
        } throws: { error in
            (error as NSError).userInfo.values.contains {
                String(describing: $0).contains("Unknown method: app.missing")
            }
        }
        
        let rejectionCount = try await webView.callAsyncJavaScript(
            """
            let failures = 0;
            for (const [method, value] of [['hidden', 123], ['ping', 'invalid']]) {
                try { await NativeBridge.app[method](value); }
                catch (_) { failures++; }
            }
            return failures;
            """,
            contentWorld: .page
        )
        #expect(rejectionCount as? Int == 2)
        
        bridge.unregisterAllPlugins()
        await #expect {
            _ = try await log(nil)
        } throws: { error in
            guard case JSBridgeError.unregisteredNamespace("app") = error else {
                return false
            }
            return true
        }
    }
    
    @Test
    func callClosureDoesNotRetainBridge() async throws {
        let webView = WKWebView()
        var bridge: JSBridge? = JSBridge(webView: webView)
        weak let weakBridge = bridge
        let log = try #require(bridge).app.log
        bridge = nil
        
        #expect(weakBridge == nil)
        
        await #expect {
            _ = try await log(nil)
        } throws: { error in
            guard case JSBridgeError.unavailable = error else { return false }
            return true
        }
    }
}

@MainActor
private final class NavigationObserver: NSObject, WKNavigationDelegate {
    private enum LoadError: Error {
        case couldNotStart
        case timeout
    }
    
    private var completion: CheckedContinuation<Void, any Error>?
    
    func load(_ html: String, in webView: WKWebView) async throws {
        webView.navigationDelegate = self
        let timeout = Task {
            try await Task.sleep(nanoseconds: 10_000_000_000)
            finish(.failure(LoadError.timeout))
        }
        defer {
            timeout.cancel()
            webView.navigationDelegate = nil
        }
        try await withCheckedThrowingContinuation { continuation in
            completion = continuation
            if webView.loadHTMLString(html, baseURL: nil) == nil {
                finish(.failure(LoadError.couldNotStart))
            }
        }
    }
    
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finish(.success(()))
    }
    
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        finish(.failure(error))
    }
    
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        finish(.failure(error))
    }
    
    private func finish(_ result: Result<Void, any Error>) {
        let continuation = completion
        completion = nil
        continuation?.resume(with: result)
    }
}
