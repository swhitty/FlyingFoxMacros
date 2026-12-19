//
//  HTTPHandlerMacro.swift
//  FlyingFox
//
//  Created by Simon Whitty on 26/10/2023.
//  Copyright © 2023 Simon Whitty. All rights reserved.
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

import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

public enum HTTPHandlerMacro: MemberMacro {

    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let memberList = declaration.memberBlock.members

        var routes = memberList.compactMap { member -> RouteDecl? in
            guard let funcDecl = FunctionDecl.make(from: member),
                  let routeAtt = funcDecl.attribute(name: "HTTPRoute") ?? funcDecl.attribute(name: "JSONRoute") else {
                return nil
            }

            let isJSON = routeAtt.name == "JSONRoute"
            let defaultHeaders = isJSON ? #"[.contentType: "application/json"]"# : "[:]"

            return RouteDecl(
                route: routeAtt.labelExpressions[0].expression,
                statusCode: routeAtt.expression(name: "statusCode")?.expression ?? ".ok",
                headers: routeAtt.expression(name: "headers")?.expression ?? defaultHeaders,
                funcDecl: funcDecl,
                isJSON: isJSON,
                encoder: routeAtt.expression(name: "encoder")?.expression ?? "JSONEncoder()",
                decoder: routeAtt.expression(name: "decoder")?.expression ?? "JSONDecoder()"
            )
        }

        if routes.isEmpty {
            context.diagnoseWarning(for: node, "No HTTPRoute found")
        }

        let cachesRoutes = canStoreStaticProperties(in: declaration, context: context)
        for i in routes.indices {
            routes[i].idx = i
            routes[i].isCached = cachesRoutes
        }

        let routeDecl: DeclSyntax = """
        func handleRequest(_ request: HTTPRequest) async throws -> HTTPResponse {
            \(raw: routes.map(\.routeSyntax).joined(separator: "\n"))
            throw HTTPUnhandledError()
        }
        """

        guard cachesRoutes, !routes.isEmpty else {
            return [routeDecl]
        }

        // Parsed once, rather than for every request
        let routesDecl: DeclSyntax = """
        nonisolated private static let \(raw: RouteDecl.cacheName): [HTTPRoute] = [
            \(raw: routes.map(\.routeInitSyntax).joined(separator: ",\n"))
        ]
        """

        return [
            routesDecl,
            routeDecl
        ]
    }
}

extension HTTPHandlerMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        [try ExtensionDeclSyntax("extension \(type.trimmed): HTTPHandler {}")]
    }
}

private extension HTTPHandlerMacro {

    /// Static stored properties aren't supported in generic types, or in types nested in one.
    /// An extension's type may be generic, so routes inside one aren't cached.
    static func canStoreStaticProperties(
        in declaration: some DeclGroupSyntax,
        context: some MacroExpansionContext
    ) -> Bool {
        guard !Syntax(declaration).isGenericContext else { return false }
#if canImport(SwiftSyntax600)
        return !context.lexicalContext.contains(where: \.isGenericContext)
#else
        return false
#endif
    }

    struct RouteDecl {
        var route: String
        var statusCode: String
        var headers: String
        var funcDecl: FunctionDecl
        var isJSON: Bool
        var encoder: String
        var decoder: String
        var idx: Int = 0
        var isCached: Bool = false

        static let cacheName = "__httpHandlerRoutes"

        var routeInitSyntax: String {
            "HTTPRoute(\"\(route)\")"
        }

        var routeExpression: String {
            isCached ? "Self.\(Self.cacheName)[\(idx)]" : routeInitSyntax
        }

        var routeSyntax: String {
            if isJSON {
                jsonRouteSyntax
            } else {
                httpRouteSyntax
            }
        }

        var responseVar: String {
            "response\(idx)"
        }

        var httpRouteSyntax: String {
            if funcDecl.returnType.isVoid {
                """
                let \(responseVar) = try await RoutedHTTPHandler.handleMatchedRequest(request, to: \(routeExpression)) { _ in
                    \(funcCallSyntax)
                    return HTTPResponse(statusCode: \(statusCode), headers: \(headers) as HTTPHeaders)
                }
                if let \(responseVar) {
                    return \(responseVar)
                }
                """
            } else {
                """
                let \(responseVar) = try await RoutedHTTPHandler.handleMatchedRequest(request, to: \(routeExpression)) { _ in
                    return \(funcCallSyntax)
                }
                if let \(responseVar) {
                    return \(responseVar)
                }
                """
            }
        }

        var jsonBodyDecodeSyntax: String {
            guard let bodyParam = funcDecl.parameters.first(where: { !$0.type.isHTTPRequest }) else {
                return ""
            }
            return """
            let body = try await \(decoder).decode(\(bodyParam.type).self, from: request.bodyData)
            """
        }

        var jsonRouteSyntax: String {
            if funcDecl.returnType.isVoid {
                """
                if await \(routeExpression) ~= request {
                \(jsonBodyDecodeSyntax)\(funcCallSyntax)
                return HTTPResponse(statusCode: \(statusCode), headers: \(headers) as HTTPHeaders)
                }
                """
            } else {
                """
                if await \(routeExpression) ~= request {
                \(jsonBodyDecodeSyntax)
                let ret = \(funcCallSyntax)
                return try HTTPResponse(
                    statusCode: \(statusCode),
                    headers: \(headers) as HTTPHeaders,
                    body: \(encoder).encode(ret)
                )
                }
                """
            }
        }

        var funcCallSyntax: String {
            var call = ""
            if funcDecl.effects.contains(.throws) {
                call += "try "
            }
            if funcDecl.effects.contains(.async) {
                call += "await "
            }
            call += funcDecl.name + "("
            call += funcDecl.parameters
                .map(\.funcCallSyntax)
                .joined(separator: ", ")

            call += ")"
            return call
        }
    }
}

private extension Syntax {

    var isGenericContext: Bool {
        if self.is(ExtensionDeclSyntax.self) {
            return true
        }
        return self.asProtocol((any WithGenericParametersSyntax).self)?.genericParameterClause != nil
    }
}

extension FunctionDecl.Parameter {

    var funcCallSyntax: String {
        let variable = type.isHTTPRequest ? "request" : "body"
        return [label, variable]
            .compactMap { $0 }
            .joined(separator: ": ")
    }
}

extension StringLiteralExprSyntax {

    func singleStringSegment() throws -> String {
        guard segments.count == 1,
              case let .stringSegment(segment)? = segments.first else {
            throw CustomError.message(
                "invalid String Literal"
            )
        }
        return segment.content.text
    }
}
