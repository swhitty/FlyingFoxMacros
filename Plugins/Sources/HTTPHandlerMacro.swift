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
            if let property = PropertyDecl.make(from: member),
               let routeAtt = property.attribute(name: "HTTPRoute") {
                return RouteDecl(
                    route: routeAtt.labelExpressions[0].expression,
                    statusCode: ".ok",
                    headers: "[:]",
                    target: .property(property),
                    isJSON: false
                )
            }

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
                target: .function(funcDecl),
                isJSON: isJSON,
                encoder: routeAtt.expression(name: "encoder").map { "with: \($0.expression)" }
                    ?? routeAtt.expression(name: "coding").map { "coding: \($0.expression)" },
                decoder: routeAtt.expression(name: "decoder").map { "with: \($0.expression)" }
                    ?? routeAtt.expression(name: "coding").map { "coding: \($0.expression)" }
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
            \(raw: routes.isEmpty ? "" : "let __matcher = HTTPRouteMatcher(request)")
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
        var target: Target
        var isJSON: Bool
        /// The argument that passes the route's encoder, if it has one, such as `with: .sharedJSON`.
        var encoder: String?
        /// The argument that passes the route's decoder, if it has one, such as `coding: .sharedJSON`.
        var decoder: String?
        var idx: Int = 0
        var isCached: Bool = false

        static let cacheName = "__httpHandlerRoutes"

        enum Target {
            /// A function that handles the route's requests.
            case function(FunctionDecl)
            /// A property whose `HTTPHandler` handles the route's requests.
            case property(PropertyDecl)
        }

        var routeInitSyntax: String {
            "HTTPRoute(\"\(route)\")"
        }

        var routeExpression: String {
            isCached ? "Self.\(Self.cacheName)[\(idx)]" : routeInitSyntax
        }

        func roles(_ funcDecl: FunctionDecl) -> [FunctionDecl.Parameter.Role] {
            funcDecl.parameterRoles(
                route: RouteParameters(route: route),
                attribute: isJSON ? "JSONRoute" : "HTTPRoute",
                allowsBody: isJSON
            ).roles
        }

        var routeSyntax: String {
            switch target {
            case .function(let funcDecl):
                functionRouteSyntax(funcDecl)
            case .property(let property):
                propertyRouteSyntax(property)
            }
        }

        func propertyRouteSyntax(_ property: PropertyDecl) -> String {
            let handler = (property.isStatic ? "Self." : "self.") + property.name
            // HTTPUnhandledError moves on to the next route, as it does in RoutedHTTPHandler
            return """
            do {
            if let __response\(idx) = try await RoutedHTTPHandler.handleMatchedRequest(__matcher, to: \(routeExpression), handler: { request in
            try await \(handler).handleRequest(request)
            }) {
            return __response\(idx)
            }
            } catch is HTTPUnhandledError {
            }
            """
        }

        func functionRouteSyntax(_ funcDecl: FunctionDecl) -> String {
            let statements = bodyStatements(funcDecl).joined(separator: "\n")
            if roles(funcDecl).contains(.request) {
                // sets the request's routeParameters while the function runs
                return """
                if let __response\(idx) = try await RoutedHTTPHandler.handleMatchedRequest(__matcher, to: \(routeExpression), handler: { request in
                \(statements)
                }) {
                return __response\(idx)
                }
                """
            } else {
                return """
                if await __matcher.matches(\(routeExpression)) {
                \(statements)
                }
                """
            }
        }

        func bodyStatements(_ funcDecl: FunctionDecl) -> [String] {
            var lines = [String]()
            let roles = roles(funcDecl)
            let parameters = zip(funcDecl.parameters, roles)

            if roles.contains(.routeParameter) {
                lines.append("let __parameters = __matcher.parameters(of: \(routeExpression))")
            }
            for (parameter, role) in parameters where role == .routeParameter {
                lines.append("""
                let \(parameter.variableName) = try _HTTPHandlerMacroSupport.routeParameter("\(parameter.name)", of: \(parameter.type).self, in: __parameters)
                """)
            }
            for (parameter, role) in parameters where role == .body {
                lines.append("""
                let \(parameter.variableName) = try await _HTTPHandlerMacroSupport.decode(\(parameter.type).self, from: request\(decoder.map { ", \($0)" } ?? ""))
                """)
            }

            let call = funcCallSyntax(funcDecl, parameters.map { $0 })
            if funcDecl.returnType.isVoid {
                lines.append(call)
                lines.append("return HTTPResponse(statusCode: \(statusCode), headers: \(headers) as HTTPHeaders)")
            } else if funcDecl.returnType.isHTTPResponse || !isJSON {
                lines.append("return \(call)")
            } else {
                lines.append("let __value = \(call)")
                lines.append("""
                return try HTTPResponse(
                    statusCode: \(statusCode),
                    headers: \(headers) as HTTPHeaders,
                    body: _HTTPHandlerMacroSupport.encode(__value\(encoder.map { ", \($0)" } ?? ""))
                )
                """)
            }
            return lines
        }

        func funcCallSyntax(
            _ funcDecl: FunctionDecl,
            _ parameters: [(FunctionDecl.Parameter, FunctionDecl.Parameter.Role)]
        ) -> String {
            var call = ""
            if funcDecl.effects.contains(.throws) {
                call += "try "
            }
            if funcDecl.effects.contains(.async) {
                call += "await "
            }
            call += "self." + funcDecl.name + "("
            call += parameters
                .map { parameter, role in
                    let value = role == .request ? "request" : parameter.variableName
                    return [parameter.label, value].compactMap { $0 }.joined(separator: ": ")
                }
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

    /// The local that holds the parameter's value in the generated handler.
    var variableName: String {
        "__" + name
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
