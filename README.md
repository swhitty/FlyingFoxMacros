[![Build](https://github.com/swhitty/FlyingFoxMacros/actions/workflows/build.yml/badge.svg)](https://github.com/swhitty/FlyingFoxMacros/actions/workflows/build.yml)
[![Platforms](https://img.shields.io/badge/platforms-iOS%20|%20macOS%20|%20tvOS%20|%20watchOS%20|%20Linux%20|%20Windows-lightgray.svg)](https://github.com/swhitty/FlyingFoxMacros/blob/main/Package.swift)
[![Swift 6.2](https://img.shields.io/badge/swift-6.2%20–%206.4-red.svg?style=flat)](https://developer.apple.com/swift)
[![Twitter](https://img.shields.io/badge/twitter-@simonwhitty-blue.svg)](http://twitter.com/simonwhitty)

# FlyingFoxMacros

Macros for [FlyingFox](https://github.com/swhitty/FlyingFox) allowing handlers to annotate functions with routes.

# Installation

FlyingFoxMacros can be installed by using Swift Package Manager.

**Note:** FlyingFoxMacros requires Swift 6.2 on Xcode 26+. It runs on iOS 13+, tvOS 13+, watchOS 8+, macOS 10.15+ and Linux. Windows 10 support is experimental.

To install using Swift Package Manager, add this to the `dependencies:` section in your Package.swift file:

```swift
.package(url: "https://github.com/swhitty/FlyingFox.git", .upToNextMajor(from: "0.29.0")),
.package(url: "https://github.com/swhitty/FlyingFoxMacros.git", .upToNextMajor(from: "0.2.0"))
```

# Usage

Methods can be annotated with `HTTPRoute` to automatically syntesise a `HTTPHandler`.

```swift
import FlyingFox
import FlyingFoxMacros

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

let server = HTTPServer(port: 80, handler: MyHandler())
try await server.start()
```

The annotations are implemented via [SE-0389 Attached Macros](https://github.com/apple/swift-evolution/blob/main/proposals/0389-attached-macros.md).

The macro synthesises conformance to `HTTPHandler` delegating handling to the first matching route. Expanding the example above to the following:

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
    let __body = try await JSONDecoder().decode(AccountRequest.self, from: request.bodyData)
    let __value = self.createAccount(body: __body)
    return try HTTPResponse(
      statusCode: .ok,
      headers: [.contentType: "application/json"] as HTTPHeaders,
      body: JSONEncoder().encode(__value)
    )
  }
  throw HTTPUnhandledError()
}
```

Routes are parsed once, and the request's path is split once. A handler that is generic, nested in a generic type or declared in an extension can't have static stored properties, so it parses its routes for each request.

`@HTTPRoute` annotations can specify specific properties of the returned `HTTPResponse`:

```swift
@HTTPRoute("/refresh", statusCode: .teapot, headers: [.eTag: "t3a"])
func refresh()
```

## Handler Properties

`@HTTPRoute` can also annotate a property, or a `static` property, whose `HTTPHandler` handles the route's requests:

```swift
@HTTPHandler
struct MyHandler {

  @HTTPRoute("GET /images/*")
  let images = DirectoryHTTPHandler(root: imagesURL, serverPath: "images")

  @HTTPRoute("/logo")
  static let logo = FileHTTPHandler(path: logoURL, contentType: "image/png")
}
```

The handler can read `request.routeParameters`. When it throws `HTTPUnhandledError`, the next matching route handles the request, as in `RoutedHTTPHandler`.

## JSON Routes

`@JSONRoute` annotations can be added to functions that accept `Codable` types. `JSONDecoder` decodes the body that is passed to the method, the returned object is encoded to the response body using `JSONEncoder`:

```swift
@JSONRoute("POST /account")
func createAccount(body: AccountRequest) -> AccountResponse
```

The original `HTTPRequest` can be optionally passed to the method:

```swift
@JSONRoute("POST /account")
func createAccount(request: HTTPRequest, body: AccountRequest) -> AccountResponse
```

## Route Parameters

A parameter named after a `:name` in the route is passed its value, converted to the parameter's type. The type must conform to [`HTTPRouteParameterValue`](https://github.com/swhitty/FlyingFox#route-parameters), as `String`, `Int`, `Double`, `Bool` and `RawRepresentable` enums can:

```swift
@JSONRoute("GET /account/:id")
func getAccount(_ id: Int) async throws -> AccountResponse

@HTTPRoute("/items/:id?colour=:colour")
func getItem(id: Int, colour: Colour) -> HTTPResponse
```

A value that can't be converted throws `HTTPRouteParameterInvalid`. A parameter with no `:name` in its route doesn't compile:

```swift
@JSONRoute("GET /account")
func getAccount(_ id: Int) -> AccountResponse  // error: missing route parameter ':id'
```

`@JSONRoute` decodes one other parameter from the body:

```swift
@JSONRoute("PUT /account/:id")
func updateAccount(_ id: Int, body: AccountRequest) -> AccountResponse
```

`HTTPRequest.routeParameters` has the values as strings, for a function that takes the `HTTPRequest`.

## Encoders and Decoders

Any `TopLevelEncoder` / `TopLevelDecoder` that encodes to and decodes from `Data` can be passed, such as `JSONEncoder` with specific coding strategies. By default `JSONEncoder()` and `JSONDecoder()` are used:

```swift
@JSONRoute("POST /account", encoder: .sharedJSON, decoder: .sharedJSON)
func createAccount(body: AccountRequest) -> AccountResponse

extension TopLevelEncoder where Self == JSONEncoder {
  static var sharedJSON: JSONEncoder {
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    return encoder
  }
}
```

A type that is both can be passed once with `coding:`:

```swift
@JSONRoute("POST /account", coding: .snakeCase)
func createAccount(body: AccountRequest) -> AccountResponse
```

`TopLevelEncoder` and `TopLevelDecoder` are Combine's protocols on Apple platforms. Elsewhere FlyingFoxMacros declares them, with `JSONEncoder`, `JSONDecoder`, `PropertyListEncoder` and `PropertyListDecoder` conforming. [SE-0569](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0569-move-toplevelencoder-and-topleveldecoder-to-the-stdlib.md) moves them to the standard library.
