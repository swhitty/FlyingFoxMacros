[![Build](https://github.com/swhitty/FlyingFoxMacros/actions/workflows/build.yml/badge.svg)](https://github.com/swhitty/FlyingFoxMacros/actions/workflows/build.yml)
[![Platforms](https://img.shields.io/badge/platforms-iOS%20|%20macOS%20|%20tvOS%20|%20watchOS%20|%20Linux%20|%20Windows-lightgray.svg)](https://github.com/swhitty/FlyingFoxMacros/blob/main/Package.swift)
[![Swift 6.2](https://img.shields.io/badge/swift-6.2%20–%206.4-red.svg?style=flat)](https://developer.apple.com/swift)
[![Twitter](https://img.shields.io/badge/twitter-@simonwhitty-blue.svg)](http://twitter.com/simonwhitty)

# FlyingFoxMacros

Macros for [FlyingFox](https://github.com/swhitty/FlyingFox) that build an `HTTPHandler` from functions and properties annotated with routes.

# Installation

FlyingFoxMacros can be installed by using Swift Package Manager.

**Note:** FlyingFoxMacros requires Swift 6.2 on Xcode 26+. It runs on iOS 13+, tvOS 13+, watchOS 8+, macOS 10.15+ and Linux. Windows 10 support is experimental.

To install using Swift Package Manager, add this to the `dependencies:` section in your Package.swift file:

```swift
.package(url: "https://github.com/swhitty/FlyingFox.git", .upToNextMajor(from: "0.29.0")),
.package(url: "https://github.com/swhitty/FlyingFoxMacros.git", .upToNextMajor(from: "0.2.0"))
```

# Usage

Annotate a type with `@HTTPHandler`, and its functions or properties with `@HTTPRoute` or `@JSONRoute`, to synthesise an `HTTPHandler`:

```swift
import FlyingFox
import FlyingFoxMacros

@HTTPHandler
struct AppHandler {

  @HTTPRoute("/ping")
  func ping() { }

  @JSONRoute("GET /account/:id")
  func getAccount(_ id: Int) async throws -> Account {
    try await store.account(id: id)
  }

  @JSONRoute("POST /account", statusCode: .created)
  func createAccount(body: NewAccount) async throws -> Account {
    try await store.create(body)
  }

  @HTTPRoute("GET /images/*")
  let images = DirectoryHTTPHandler(root: imagesURL, serverPath: "images")
}

let server = HTTPServer(port: 80, handler: AppHandler())
try await server.run()
```

Each request goes to the first route that matches it. When none match, the handler throws `HTTPUnhandledError`, so it can be nested in another handler:

```swift
var handler = RoutedHTTPHandler()
handler.appendRoute("GET /health") { _ in HTTPResponse(statusCode: .ok) }
handler.appendRoute("*", to: AppHandler())
handler.appendRoute("*", to: .file(named: "404.html"))
```

Routes use FlyingFox's [route syntax](https://github.com/swhitty/FlyingFox#routes): methods, wildcards, query items and headers.

## HTTP Routes

A function annotated with `@HTTPRoute` can return an `HTTPResponse`:

```swift
@HTTPRoute("GET /hello")
func hello() -> HTTPResponse {
  HTTPResponse(statusCode: .ok, body: Data("Hello".utf8))
}
```

Or return nothing, to respond with `200 OK`, or the status code and headers in its annotation:

```swift
@HTTPRoute("DELETE /cache", statusCode: .noContent, headers: [.cacheControl: "no-store"])
func clearCache() async { }
```

It can take the `HTTPRequest`, and be `async` and `throws`:

```swift
@HTTPRoute("POST /upload")
func upload(_ request: HTTPRequest) async throws -> HTTPResponse {
  let data = try await request.bodyData
  try await store.save(data)
  return HTTPResponse(statusCode: .created)
}
```

## Route Parameters

A parameter named after a `:name` in the route is passed its value, converted to the parameter's type:

```swift
@HTTPRoute("GET /items/:id?colour=:colour")
func getItem(id: Int, colour: Colour) -> HTTPResponse

enum Colour: String, HTTPRouteParameterValue {
  case red, green, blue
}
```

The type must conform to [`HTTPRouteParameterValue`](https://github.com/swhitty/FlyingFox#route-parameters), as `String`, `Int`, `Double`, `Bool` and the other integer types do. An enum with one of them as its raw value only needs to declare it.

A value that can't be converted, such as `/items/abc`, throws `HTTPRouteParameterInvalid`. A parameter with no `:name` in its route doesn't compile:

```swift
@JSONRoute("GET /account")
func getAccount(_ id: Int) -> Account  // error: missing route parameter ':id'
```

A function that takes the `HTTPRequest` can also read the values as strings from `request.routeParameters`.

## JSON Routes

`@JSONRoute` decodes the request's body into the function's `Decodable` parameter, and encodes the `Encodable` value it returns into the response's body, with `Content-Type: application/json`:

```swift
@JSONRoute("POST /account")
func createAccount(body: NewAccount) -> Account
```

It can be combined with route parameters and the `HTTPRequest`:

```swift
@JSONRoute("PUT /account/:id")
func updateAccount(_ request: HTTPRequest, id: Int, body: AccountUpdate) async throws -> Account
```

A function that returns nothing responds with no body, and one that returns `HTTPResponse` makes its own response:

```swift
@JSONRoute("DELETE /account/:id", statusCode: .noContent)
func deleteAccount(_ id: Int) async throws
```

## Encoders and Decoders

`JSONEncoder()` and `JSONDecoder()` are used by default. Any `TopLevelEncoder` / `TopLevelDecoder` that encodes to and decodes from `Data` can be passed instead, such as `JSONEncoder` with other strategies:

```swift
@JSONRoute("POST /account", encoder: .snakeCase, decoder: .snakeCase)
func createAccount(body: NewAccount) -> Account

extension TopLevelEncoder where Self == JSONEncoder {
  static var snakeCase: JSONEncoder {
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    return encoder
  }
}
```

A type that is both can be passed once with `coding:`:

```swift
@JSONRoute("POST /account", coding: .appCoder)
func createAccount(body: NewAccount) -> Account

extension TopLevelEncoder where Self == AppCoder {
  static var appCoder: AppCoder { AppCoder() }
}
```

`TopLevelEncoder` and `TopLevelDecoder` are Combine's protocols on Apple platforms. Elsewhere FlyingFoxMacros declares them, with `JSONEncoder`, `JSONDecoder`, `PropertyListEncoder` and `PropertyListDecoder` conforming. [SE-0569](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0569-move-toplevelencoder-and-topleveldecoder-to-the-stdlib.md) moves them to the standard library.

## Handler Properties

`@HTTPRoute` can annotate a property whose `HTTPHandler` handles the route's requests, such as FlyingFox's [file and directory handlers](https://github.com/swhitty/FlyingFox#handlers). The property can be `static`, or computed:

```swift
@HTTPHandler
struct AppHandler {

  @HTTPRoute("GET /images/*")
  let images = DirectoryHTTPHandler(root: imagesURL, serverPath: "images")

  @HTTPRoute("GET /logo")
  static let logo = FileHTTPHandler(path: logoURL, contentType: "image/png")

  @HTTPRoute("/accounts/*")
  var accounts: AccountsHandler {
    AccountsHandler(store: store)
  }
}
```

The handler can read `request.routeParameters`. When it throws `HTTPUnhandledError`, as a nested `@HTTPHandler` does when none of its routes match, the request moves on to the next route:

```swift
@HTTPHandler
struct AccountsHandler {
  let store: AccountStore

  @JSONRoute("GET /accounts/:id")
  func getAccount(_ id: Int) async throws -> Account {
    try await store.account(id: id)
  }
}
```

## Generic Handlers and Extensions

Routes can be declared in generic handlers, in types nested in generic types, and in extensions:

```swift
@HTTPHandler
struct StoreHandler<Store: AccountStore> {
  let store: Store

  @JSONRoute("GET /account/:id")
  func getAccount(_ id: Int) async throws -> Account {
    try await store.account(id: id)
  }
}
```

## Generated Code

The annotations are implemented with [SE-0389 Attached Macros](https://github.com/apple/swift-evolution/blob/main/proposals/0389-attached-macros.md). `@HTTPHandler` adds conformance to `HTTPHandler`, with a `handleRequest(_:)` that delegates to the first matching route:

```swift
@HTTPHandler
struct MyHandler {

  @HTTPRoute("/ping")
  func ping() { }

  @HTTPRoute("/pong")
  func getPong(_ request: HTTPRequest) -> HTTPResponse {
    HTTPResponse(statusCode: .accepted)
  }

  @JSONRoute("POST /account")
  func createAccount(body: AccountRequest) -> AccountResponse {
    AccountResponse(id: UUID(), balance: body.balance)
  }
}
```

Expands to:

```swift
nonisolated private static let __httpHandlerRoutes: [HTTPRoute] = [
  HTTPRoute("/ping"),
  HTTPRoute("/pong"),
  HTTPRoute("POST /account")
]

func handleRequest(_ request: HTTPRequest) async throws -> HTTPResponse {
  let __matcher = HTTPRouteMatcher(request)
  if await __matcher.matches(Self.__httpHandlerRoutes[0]) {
    self.ping()
    return HTTPResponse(statusCode: .ok, headers: [:] as HTTPHeaders)
  }
  if let __response1 = try await RoutedHTTPHandler.handleMatchedRequest(__matcher, to: Self.__httpHandlerRoutes[1], handler: { request in
    return self.getPong(request)
  }) {
    return __response1
  }
  if await __matcher.matches(Self.__httpHandlerRoutes[2]) {
    let __body = try await _HTTPHandlerMacroSupport.decode(AccountRequest.self, from: request)
    let __value = self.createAccount(body: __body)
    return try HTTPResponse(
      statusCode: .ok,
      headers: [.contentType: "application/json"] as HTTPHeaders,
      body: _HTTPHandlerMacroSupport.encode(__value)
    )
  }
  throw HTTPUnhandledError()
}
```

Routes are parsed once, and each request's path is split once. A handler that is generic, nested in a generic type or declared in an extension can't have static stored properties, so it parses its routes for each request.
