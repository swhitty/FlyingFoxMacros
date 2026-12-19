//
//  RouteParameterTests.swift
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

struct RouteParameterTests {

    let handler = ParameterHandler()

    @Test
    func jsonRouteParameter() async throws {
        let response = try await handler.handleRequest(.make(path: "/account/42"))
        #expect(await response.jsonBody == ["id": 42, "name": "Fish"])
    }

    @Test
    func jsonRouteParameterAndBody() async throws {
        let response = try await handler.handleRequest(
            .make(method: .POST, path: "/account/7", body: #"{"name": "Chips"}"#.data(using: .utf8)!)
        )
        #expect(await response.jsonBody == ["id": 7, "name": "Chips"])
    }

    @Test
    func jsonRouteParameterWithRequest() async throws {
        let response = try await handler.handleRequest(.make(path: "/request/shrimp"))
        #expect(await response.jsonBody == ["id": 0, "name": "shrimp"])
    }

    @Test
    func httpRoutePathAndQueryParameters() async throws {
        let response = try await handler.handleRequest(
            .make(path: "/item/3", query: [.init(name: "colour", value: "red")])
        )
        #expect(response.headers[HTTPHeader("Item")] == "3 red")
    }

    @Test
    func httpRouteParameterWithRequest() async throws {
        let response = try await handler.handleRequest(.make(path: "/echo/fish/5"))
        #expect(response.headers[HTTPHeader("Echo")] == "fish fish 5")
    }

    @Test
    func invalidParameterThrows() async {
        await #expect(throws: HTTPRouteParameterInvalid.self) {
            try await handler.handleRequest(.make(path: "/account/fish"))
        }
        await #expect(throws: HTTPRouteParameterInvalid.self) {
            try await handler.handleRequest(.make(path: "/item/3", query: [.init(name: "colour", value: "pink")]))
        }
    }
}

@HTTPHandler
struct ParameterHandler {

    @JSONRoute("GET /account/:id")
    func account(_ id: Int) -> Account {
        Account(id: id, name: "Fish")
    }

    @JSONRoute("POST /account/:id")
    func update(_ id: Int, _ update: AccountUpdate) async throws -> Account {
        Account(id: id, name: update.name)
    }

    @JSONRoute("GET /request/:name")
    func request(_ request: HTTPRequest) -> Account {
        Account(id: 0, name: request.routeParameters["name"] ?? "")
    }

    @HTTPRoute("/item/:id?colour=:colour")
    func item(id: UInt8, colour: Colour) -> HTTPResponse {
        HTTPResponse(statusCode: .ok, headers: [HTTPHeader("Item"): "\(id) \(colour.rawValue)"] as HTTPHeaders)
    }

    @HTTPRoute("/echo/:text/:count")
    func echo(_ request: HTTPRequest, text: String, count: Int) -> HTTPResponse {
        let routeText = request.routeParameters["text"] ?? ""
        return HTTPResponse(statusCode: .ok, headers: [HTTPHeader("Echo"): "\(routeText) \(text) \(count)"] as HTTPHeaders)
    }

    struct Account: Encodable {
        var id: Int
        var name: String
    }

    struct AccountUpdate: Decodable {
        var name: String
    }

    enum Colour: String, HTTPRouteParameterValue {
        case red
        case green
    }
}

private extension HTTPResponse {

    var jsonBody: NSDictionary? {
        get async {
            guard let data = try? await bodyData,
                  let object = try? JSONSerialization.jsonObject(with: data, options: []) else {
                return nil
            }
            return object as? NSDictionary
        }
    }
}
