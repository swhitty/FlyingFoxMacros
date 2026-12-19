//
//  HTTPHandlerMacroSupport.swift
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


import FlyingFox

/// Called by the code that `@HTTPHandler` generates. Not for use elsewhere.
public enum _HTTPHandlerMacroSupport {

    /// The value of a route parameter, converted to a function's parameter type.
    /// - Throws: `HTTPRouteParameterInvalid` when the value can't be converted.
    public static func routeParameter<T: HTTPRouteParameterValue>(
        _ name: String,
        of type: T.Type,
        in parameters: [HTTPRequest.RouteParameter]
    ) throws -> T {
        guard let value = parameters.first(where: { $0.name == name })?.value else {
            // a matched route has a value for each of its parameters
            throw HTTPUnhandledError()
        }
        return try T(parameter: value)
    }
}
