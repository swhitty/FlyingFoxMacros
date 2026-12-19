//
//  RouteMacroTests.swift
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


@testable import Plugins
import SwiftDiagnostics
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import SwiftSyntaxMacrosGenericTestSupport
import Testing

struct RouteMacroTests {

    @Test
    func routeParameters() {
        #expect(RouteParameters(route: "/account/:id").names == ["id"])
        #expect(RouteParameters(route: "GET /account/:id/:name").names == ["id", "name"])
        #expect(RouteParameters(route: "GET,POST /a/:id?sort=:sort&x=1").names == ["id", "sort"])
        #expect(RouteParameters(route: "/a/:/b").names == [])
        #expect(RouteParameters(route: "*").names == [])
    }

    @Test
    func jsonRouteParameterHasNoErrors() {
        assertRoute(
            """
            @JSONRoute("POST /account/:id")
            func update(_ request: HTTPRequest, _ id: Int, _ body: AccountUpdate) -> Account { }
            """,
            diagnostics: []
        )
    }

    @Test
    func jsonRouteMissingParameter() {
        assertRoute(
            """
            @JSONRoute("/account")
            func account(_ id: Int) -> Account { }
            """,
            diagnostics: [
                DiagnosticSpec(message: "missing route parameter ':id'", line: 2, column: 14)
            ]
        )
    }

    @Test
    func jsonRouteMisspelledParameter() {
        assertRoute(
            """
            @JSONRoute("/account/:identifier")
            func account(_ id: Swift.Int) -> Account { }
            """,
            diagnostics: [
                DiagnosticSpec(message: "missing route parameter ':id'", line: 2, column: 14)
            ]
        )
    }

    @Test
    func jsonRouteTwoBodies() {
        assertRoute(
            """
            @JSONRoute("POST /account")
            func account(_ a: Account, _ b: Account) -> Account { }
            """,
            diagnostics: [
                DiagnosticSpec(message: "@JSONRoute accepts only one body parameter", line: 2, column: 28)
            ]
        )
    }

    @Test
    func httpRouteMissingParameter() {
        assertRoute(
            """
            @HTTPRoute("/account/:id")
            func account(id: Int, name: String) -> HTTPResponse { }
            """,
            diagnostics: [
                DiagnosticSpec(message: "missing route parameter ':name'", line: 2, column: 23)
            ]
        )
    }

    @Test
    func httpRouteBodyIsMissingParameter() {
        assertRoute(
            """
            @HTTPRoute("/account")
            func account(_ account: Account) -> HTTPResponse { }
            """,
            diagnostics: [
                DiagnosticSpec(message: "missing route parameter ':account'", line: 2, column: 14)
            ]
        )
    }

    @Test
    func httpRouteTwoRequests() {
        assertRoute(
            """
            @HTTPRoute("/account")
            func account(_ a: HTTPRequest, _ b: HTTPRequest) { }
            """,
            diagnostics: [
                DiagnosticSpec(message: "@HTTPRoute accepts only one HTTPRequest parameter", line: 2, column: 32)
            ]
        )
    }

    @Test
    func handlerProperty() {
        assertRoute(
            """
            @HTTPRoute("/images/*")
            static let images = DirectoryHTTPHandler(root: root)
            """,
            diagnostics: []
        )
    }

    @Test
    func handlerPropertyIgnoresResponseOptions() {
        assertRoute(
            """
            @HTTPRoute("/images/*", statusCode: .ok, headers: [:])
            let images = DirectoryHTTPHandler(root: root)
            """,
            diagnostics: [
                DiagnosticSpec(message: "statusCode is unused for an HTTPHandler property", line: 1, column: 1, severity: .warning),
                DiagnosticSpec(message: "headers is unused for an HTTPHandler property", line: 1, column: 1, severity: .warning)
            ]
        )
    }

    @Test
    func handlerPropertyNeedsOneName() {
        assertRoute(
            """
            @HTTPRoute("/images/*")
            let a = Handler(), b = Handler()
            """,
            diagnostics: [
                DiagnosticSpec(message: "peer macro can only be applied to a single variable", line: 1, column: 1)
            ]
        )
        assertRoute(
            """
            @HTTPRoute("/images/*")
            let (a, b) = (Handler(), Handler())
            """,
            diagnostics: [
                DiagnosticSpec(message: "@HTTPRoute can only be attached to a property with one name", line: 1, column: 1)
            ]
        )
    }

    @Test
    func jsonRouteProperty() {
        assertRoute(
            """
            @JSONRoute("/images/*")
            let images = Handler()
            """,
            diagnostics: [
                DiagnosticSpec(message: "@JSONRoute can only be attached to functions", line: 1, column: 1)
            ]
        )
    }
}

private let macroSpecs: [String: MacroSpec] = [
    "HTTPRoute": MacroSpec(type: HTTPRouteMacro.self),
    "JSONRoute": MacroSpec(type: JSONRouteMacro.self)
]

/// Expands a route macro, which leaves its function unchanged, and checks its diagnostics.
private func assertRoute(
    _ source: String,
    diagnostics: [DiagnosticSpec],
    sourceLocation: SourceLocation = #_sourceLocation
) {
    let function = source.split(separator: "\n").dropFirst().joined(separator: "\n")
    assertMacroExpansion(
        source,
        expandedSource: function,
        diagnostics: diagnostics,
        macroSpecs: macroSpecs,
        failureHandler: { failure in
            Issue.record(Comment(rawValue: failure.message), sourceLocation: sourceLocation)
        }
    )
}
