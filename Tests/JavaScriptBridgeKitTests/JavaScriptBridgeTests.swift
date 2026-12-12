//===----------------------------------------------------------*- Swift -*-===//
//
// Created by DouKing on 2026/11/22.
// Copyright © 2026 DouKing. All rights reserved.
//
//===----------------------------------------------------------------------===//

import Testing
import Foundation
import WebKit
import JavaScriptBridgeKit

@MainActor
struct JavaScriptBridgeTests {
    @Test
    func cachesOneBridgeAndInjectsOneScriptPerWebView() async throws {
        let webView = WKWebView()
        let otherWebView = WKWebView()
        let bridge = try #require(webView.jsBridge as? JSBridge)
        let cached = try #require(webView.jsBridge as? JSBridge)
        let other = try #require(otherWebView.jsBridge as? JSBridge)
        
        #expect(bridge === cached)
        #expect(bridge !== other)
        #expect(webView.configuration.userContentController.userScripts.count == 1)
        #expect(otherWebView.configuration.userContentController.userScripts.count == 1)
    }
    
    @Test
    func rejectsInvalidNamespaceWithoutRegisteringPlugin() async throws {
        let webView = WKWebView()
        let bridge = JSBridge(webView: webView)
        defer { withExtendedLifetime(webView) {} }
        
        #expect(throws: JSBridgeError.invalidNamespace("invalid-name")) {
            try bridge.registerPlugin(InvalidNamespacePlugin())
        }
    }
    
    @Test
    func unregistersOnlyTheRequestedPluginAndAllowsReregistration() async throws {
        let webView = WKWebView()
        let bridge = JSBridge(webView: webView)
        defer {
            withExtendedLifetime(webView) {
                bridge.unregisterAllPlugins()
            }
        }
        
        try bridge.registerPlugin(AppPlugin())
        try bridge.registerPlugin(OtherPlugin())
        
        bridge.unregisterPlugin(name: "app")
        bridge.unregisterPlugin(name: "app")
        
        await #expect(throws: JSBridgeError.unregisteredNamespace("app")) {
            try await bridge.app.log(nil)
        }
        
        await #expect(throws: JSBridgeError.duplicateNamespace("other")) {
            try await bridge.registerPlugin(OtherPlugin())
        }
        
        try bridge.registerPlugin(AppPlugin())
        
        bridge.unregisterAllPlugins()
        try bridge.registerPlugin(AppPlugin())
        try bridge.registerPlugin(OtherPlugin())
    }
    
    @Test
    func rejectsNonJSONPayloadsBeforeCallingWebKit() async throws {
        let webView = WKWebView()
        let bridge = JSBridge(webView: webView)
        defer {
            withExtendedLifetime(webView) {
                bridge.unregisterAllPlugins()
            }
        }
        
        try bridge.registerPlugin(AppPlugin())
        
        await #expect(throws: JSBridgeError.invalidPayload) {
            try await bridge.app.log(["date": Date()])
        }
    }
    
    @Test
    func pluginOwnershipFollowsWebKitHandler() async throws {
        let webView = WKWebView()
        let controller = webView.configuration.userContentController
        let bridge = JSBridge(webView: webView)
        defer {
            withExtendedLifetime(webView) {
                bridge.unregisterAllPlugins()
            }
        }
        
        weak var weakPlugin: AppPlugin?
        try autoreleasepool {
            let plugin = AppPlugin()
            weakPlugin = plugin
            try bridge.registerPlugin(plugin)
        }
        #expect(weakPlugin != nil)
        
        autoreleasepool {
            controller.removeScriptMessageHandler(forName: AppPlugin.namespace, contentWorld: .page)
        }
        #expect(weakPlugin == nil)
    }
    
    @Test
    func releasesWebViewAndReportsUnavailable() async throws {
        weak var weakWebView: WKWebView?
        let bridge = try autoreleasepool {
            let webView = WKWebView()
            weakWebView = webView
            let bridge = JSBridge(webView: webView)
            try bridge.registerPlugin(AppPlugin())
            return bridge
        }
        
        #expect(weakWebView == nil)
        
        #expect(throws: JSBridgeError.unavailable) {
            try bridge.registerPlugin(OtherPlugin())
        }
        
        await #expect(throws: JSBridgeError.unavailable) {
            try await bridge.app.log(nil)
        }
    }
}

@JSPlugin("invalid-name")
private struct InvalidNamespacePlugin {}

@JSPlugin("other")
private struct OtherPlugin {}
