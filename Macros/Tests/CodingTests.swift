//
//  CodingTests.swift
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
#if canImport(Combine)
import Combine
#endif

struct CodingTests {

    let handler = CodingHandler()

    @Test
    func sharedEncoderAndDecoder() async throws {
        let response = try await handler.handleRequest(
            .make(method: .POST, path: "/shared", body: #"{"first_name": "Fish"}"#.data(using: .utf8)!)
        )
        #expect(await response.bodyText == #"{"first_name":"Fish!"}"#)
    }

    @Test
    func coding() async throws {
        let response = try await handler.handleRequest(
            .make(method: .POST, path: "/coding", body: #"{"first_name": "Chips"}"#.data(using: .utf8)!)
        )
        #expect(await response.bodyText == #"{"first_name":"Chips!"}"#)
    }

    @Test
    func explicitEncoder() async throws {
        let response = try await handler.handleRequest(.make(path: "/explicit"))
        #expect(await response.bodyText == #"{"firstName":"Shrimp"}"#)
    }

    @Test
    func handlerWithoutFoundationImport() async throws {
        let response = try await NoFoundationHandler().handleRequest(
            .make(method: .POST, path: "/sum", body: "[1, 2, 3]".data(using: .utf8)!)
        )
        #expect(await response.bodyText == "6")
    }
}

@HTTPHandler
struct CodingHandler {

    @JSONRoute("POST /shared", encoder: .sharedJSON, decoder: .sharedJSON)
    func shared(_ person: Person) -> Person {
        Person(firstName: person.firstName + "!")
    }

    @JSONRoute("POST /coding", coding: .snakeCase)
    func coding(_ person: Person) -> Person {
        Person(firstName: person.firstName + "!")
    }

    @JSONRoute("GET /explicit", encoder: JSONEncoder())
    func explicit() -> Person {
        Person(firstName: "Shrimp")
    }

    struct Person: Codable {
        var firstName: String
    }
}

extension TopLevelEncoder where Self == JSONEncoder {
    static var sharedJSON: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return encoder
    }
}

extension TopLevelDecoder where Self == JSONDecoder {
    static var sharedJSON: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }
}

struct SnakeCaseCoding: TopLevelEncoder, TopLevelDecoder {
    func encode<T: Encodable>(_ value: T) throws -> Data {
        try JSONEncoder.sharedJSON.encode(value)
    }
    func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try JSONDecoder.sharedJSON.decode(type, from: data)
    }
}

extension TopLevelEncoder where Self == SnakeCaseCoding {
    static var snakeCase: SnakeCaseCoding { SnakeCaseCoding() }
}

private extension HTTPResponse {
    var bodyText: String? {
        get async {
            guard let data = try? await bodyData else { return nil }
            return String(data: data, encoding: .utf8)
        }
    }
}
