# JavaScriptBridgeKit

The `JavaScriptBridgeKit` is a lightweight package used to comunicate with js. 

<img src="./Example/demo.gif" style="float:right">

## Features

- [x] Support namespace
- [x] Support promise
- [x] Using Swift macro to simplify the invocation

## Requirements

- iOS 15.0+
- Swift 6.2+

## Usage

#### Native side

```swift
// define a plugin to export methods to JS side
@JSPlugin("appInfo")
struct AppInfo {    
    @JSMethod("hello")
    func hello(parameters: String) -> String {
        print("native receive js calling hello", parameters)
        return "Hello \(parameters)!"
    }
}

// register the plugin into bridge to enable the plugin
try bridge.registerPlugin(AppInfo())

// native call js method 'log' under namespace 'appInfo'
let result = try await bridge.appInfo.log(["id": "123"])
```

`@JSPlugin` generates the namespaces, protocol confermance, and asynchronous dispatch for structs and classes. A `@JSmethod` instance method can take one parameters and an optional callback (call js method) or declare no arguments. Methods can return a JSON-compatible value directly, such as `String` or `Bool`, or `nil` for JavaScript `null`. The return type is independent of `async`, `throws`, or typed `throws(Failure)`. A throws error rejects the promise. Omit the return type (or declare `Void`) to resolve the promise with `null`, or declare `Result<Success, Failure>` explicitly to resolve with `.success` or reject with `.failure`.

`@JSPlugin` applies `@MainActor` to methods marked `@JSMethod`, including async methods. You do not need to add it to each exported method.

#### JS side

```javascript
// Use js object `window.NativeBridge` call native method or register method for native.
window.NativeBridge.appInfo.hello("John")
  .then(data => log('JS got native `hello` response', data))
  .catch(error => log('JS got native `hello` error', error.message));

// register method before calling from Swift
window.NativeBridge.appInfo.registerMethod('log', async (data) => {
  var id = data['id'];
  log('Native calling js method `log`', message);
  return `Logged ${id}`;
});

// can also use registerPlugin to register callbacks
window.NativeBridge.appInfo.registerPlugin({
    async log({ id }) => { return `Logged ${id}`; },
    greet(name) { return `Hello, ${name}`; }
});
```

Register JavaScript callbacks on the page befor calling them from Swift. Use `registerPlugin` for an object of named callbacks or `registerMethod(name, callback)` for one callback. Each namespace has its own methods, and each name can be registered once per page. Callbacks can return a value or a Promise.

## Installation

Simply add the following line to your Package.swift:

```swift
.package(url: "https://github.com/DouKing/JavaScriptBridgeKit.git", from: "0.1.0"),
```

## License

See file `LICENSE`
