//
//  RouteParameters.swift
//  FlyingFox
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


import SwiftSyntax
import SwiftSyntaxMacros

/// The names of the `:name` parameters in a route, such as `id` and `sort` in
/// `GET /account/:id?sort=:sort`.
struct RouteParameters: Equatable {
    var names: [String]

    init(route: String) {
        var target = Substring(route)
        let parts = route.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        if parts.count > 1 && !parts[0].hasPrefix("/") {
            target = parts[1]
        }

        let pathAndQuery = target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        var names = pathAndQuery[0]
            .split(separator: "/")
            .compactMap(\.parameterName)

        if pathAndQuery.count > 1 {
            names += pathAndQuery[1]
                .split(separator: "&")
                .compactMap { $0.split(separator: "=", maxSplits: 1).dropFirst().first?.parameterName }
        }
        self.names = names
    }

    func contains(_ name: String) -> Bool {
        names.contains(name)
    }
}

private extension Substring {
    var parameterName: String? {
        guard hasPrefix(":"), count > 1 else { return nil }
        return String(dropFirst())
    }
}

extension FunctionDecl.Parameter {

    enum Role: Equatable {
        case request
        case routeParameter
        case body
    }
}

extension FunctionDecl {

    struct ParameterError: Error {
        var parameter: Parameter
        var message: String
    }

    /// What each parameter is passed from, or the errors that stop it being called.
    /// - Parameters:
    ///   - route: the route of the function's attribute.
    ///   - attribute: the attribute's name, for messages.
    ///   - allowsBody: whether a parameter may be decoded from the request's body.
    func parameterRoles(
        route: RouteParameters,
        attribute: String,
        allowsBody: Bool
    ) -> (roles: [Parameter.Role], errors: [ParameterError]) {
        var roles = [Parameter.Role]()
        var errors = [ParameterError]()

        for parameter in parameters {
            if parameter.type.isHTTPRequest {
                if roles.contains(.request) {
                    errors.append(ParameterError(
                        parameter: parameter,
                        message: "@\(attribute) accepts only one HTTPRequest parameter"
                    ))
                }
                roles.append(.request)
            } else if route.contains(parameter.name) {
                roles.append(.routeParameter)
            } else if allowsBody && !parameter.type.isRouteParameterType {
                if roles.contains(.body) {
                    errors.append(ParameterError(
                        parameter: parameter,
                        message: "@\(attribute) accepts only one body parameter"
                    ))
                }
                roles.append(.body)
            } else {
                errors.append(ParameterError(
                    parameter: parameter,
                    message: "missing route parameter ':\(parameter.name)'"
                ))
                roles.append(.routeParameter)
            }
        }

        return (roles, errors)
    }
}

extension FunctionDecl {

    var routeParameters: RouteParameters {
        RouteParameters(route: routeAttribute?.labelExpressions.first?.expression ?? "")
    }

    var routeAttribute: Attribute? {
        attribute(name: "HTTPRoute") ?? attribute(name: "JSONRoute")
    }

    /// Diagnoses each parameter that can't be passed to the function.
    @discardableResult
    func diagnoseParameters(
        attribute: Attribute,
        allowsBody: Bool,
        in context: some MacroExpansionContext
    ) -> [Parameter.Role] {
        let result = parameterRoles(
            route: RouteParameters(route: attribute.labelExpressions.first?.expression ?? ""),
            attribute: attribute.name,
            allowsBody: allowsBody
        )
        for error in result.errors {
            if let syntax = error.parameter.syntax {
                context.diagnoseError(for: syntax, error.message)
            }
        }
        return result.roles
    }
}

extension String {

    /// The types FlyingFox converts route parameters to, which are never a JSON body.
    var isRouteParameterType: Bool {
        let name = hasPrefix("Swift.") ? String(dropFirst(6)) : self
        switch name {
        case "String", "Bool", "Double", "Float", "Float32",
             "Int", "Int64", "Int32", "Int16", "Int8",
             "UInt", "UInt64", "UInt32", "UInt16", "UInt8":
            return true
        default:
            return false
        }
    }
}
