//
//  HandlerPropertyTests.swift
//  FlyingFoxMacros
//
//  Created by Simon Whitty on 19/12/2026.
//  Copyright © 2026 Simon Whitty. All rights reserved.
//
//  Distributed under the permissive MIT license
//  Get the latest version from here:
//
//  https://github.com/swhitty/FlyingFox
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to deal
//  in the Software without restriction, including without limitation the rights
//  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
//  copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in all
//  copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
//  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
//  SOFTWARE.
//


import Foundation
import FlyingFox
import FlyingFoxMacros
import Testing

struct HandlerPropertyTests {

    let handler = PropertyHandler()

    @Test
    func propertyHandlesRoute() async throws {
        let response = try await handler.handleRequest(.make(path: "/echo/fish"))
        #expect(response.headers[HTTPHeader("Echo")] == "echo fish")
    }

    @Test
    func staticPropertyHandlesRoute() async throws {
        let response = try await handler.handleRequest(.make(path: "/static/chips"))
        #expect(response.headers[HTTPHeader("Echo")] == "static /static/chips")
    }

    @Test
    func computedPropertyHandlesRoute() async throws {
        let response = try await handler.handleRequest(.make(path: "/computed"))
        #expect(response.headers[HTTPHeader("Echo")] == "computed /computed")
    }

    @Test
    func closureHandler() async throws {
        let response = try await handler.handleRequest(.make(path: "/closure"))
        #expect(response.statusCode == .teapot)
    }

    @Test
    func fileHandler() async throws {
        let response = try await handler.handleRequest(.make(path: "/file"))
        #expect(response.statusCode == .ok)
        let text = await response.bodyText
        #expect(text?.contains("struct HandlerPropertyTests") == true)
    }

    @Test
    func unhandledErrorFallsThroughToNextRoute() async throws {
        let nested = try await handler.handleRequest(.make(path: "/nested/a"))
        #expect(nested.statusCode == .ok)

        let next = try await handler.handleRequest(.make(path: "/nested/b"))
        #expect(next.statusCode == .accepted)

        await #expect(throws: HTTPUnhandledError.self) {
            try await handler.handleRequest(.make(path: "/nested/c"))
        }
    }

    @Test
    func otherErrorsAreThrown() async {
        await #expect(throws: FailingHandler.Failure.self) {
            try await handler.handleRequest(.make(path: "/failing"))
        }
    }
}

@HTTPHandler
struct PropertyHandler {

    @HTTPRoute("/echo/:name")
    let echo = EchoHandler()

    @HTTPRoute("/static/*")
    static let shared = EchoHandler(prefix: "static")

    @HTTPRoute("/computed")
    var computed: some HTTPHandler {
        EchoHandler(prefix: "computed")
    }

    @HTTPRoute("/closure")
    let closure = ClosureHTTPHandler { _ in HTTPResponse(statusCode: .teapot) }

    @HTTPRoute("/file")
    let file = FileHTTPHandler(path: URL(fileURLWithPath: #filePath), contentType: "text/plain")

    @HTTPRoute("/nested/*")
    let nested = NestedHandler()

    @HTTPRoute("/nested/b", statusCode: .accepted)
    func nestedB() { }

    @HTTPRoute("/failing")
    let failing = FailingHandler()
}

struct EchoHandler: HTTPHandler {
    var prefix = "echo"

    func handleRequest(_ request: HTTPRequest) async throws -> HTTPResponse {
        let value = request.routeParameters["name"] ?? request.path
        return HTTPResponse(statusCode: .ok, headers: [HTTPHeader("Echo"): "\(prefix) \(value)"] as HTTPHeaders)
    }
}

@HTTPHandler
struct NestedHandler {

    @HTTPRoute("/nested/a")
    func a() { }
}

struct FailingHandler: HTTPHandler {
    struct Failure: Error { }

    func handleRequest(_ request: HTTPRequest) async throws -> HTTPResponse {
        throw Failure()
    }
}

private extension HTTPResponse {
    var bodyText: String? {
        get async {
            guard let data = try? await bodyData else { return nil }
            return String(data: data, encoding: .utf8)
        }
    }
}
