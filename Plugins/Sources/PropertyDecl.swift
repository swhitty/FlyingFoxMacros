//
//  PropertyDecl.swift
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

/// A property whose value is the `HTTPHandler` for a route, such as
/// `@HTTPRoute("/images/*") let images = DirectoryHTTPHandler(...)`.
struct PropertyDecl {
    var name: String
    var isStatic: Bool
    var attributes: [FunctionDecl.Attribute]

    func attribute(name: String) -> FunctionDecl.Attribute? {
        attributes.first { $0.name == name }
    }
}

extension PropertyDecl {

    static func make(from syntax: MemberBlockItemSyntax) -> Self? {
        guard let variable = syntax.decl.as(VariableDeclSyntax.self) else {
            return nil
        }
        return make(from: variable)
    }

    /// - Returns: `nil` unless the declaration names exactly one property.
    static func make(from syntax: VariableDeclSyntax) -> Self? {
        guard syntax.bindings.count == 1,
              let name = syntax.bindings.first?.pattern.as(IdentifierPatternSyntax.self)?.identifier.text else {
            return nil
        }

        return PropertyDecl(
            name: name,
            isStatic: syntax.modifiers.contains {
                $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class)
            },
            attributes: syntax.attributes
                .compactMap { $0.as(AttributeSyntax.self) }
                .compactMap(FunctionDecl.Attribute.make)
        )
    }
}
