//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift open source project
//
// Copyright (c) 2023 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0
//
// See LICENSE.txt for license information
// See CONTRIBUTORS.txt for the list of Swift project authors
//
// SPDX-License-Identifier: Apache-2.0
//
//===----------------------------------------------------------------------===//

import Foundation
@_spi(HTTPTypesBenchmarking) import HTTPTypes
import Testing

extension HTTPField.Name {
    static let acceptEncodingLower = HTTPField.Name("accept-encoding")!
    static let acceptEncodingMixed = HTTPField.Name("aCcEpT-eNcOdInG")!
    static let acceptEncodingUpper = HTTPField.Name("ACCEPT-ENCODING")!
    static let acceptLanguageUpper = HTTPField.Name("ACCEPT-LANGUAGE")!
}

@Suite struct HTTPTypesTests {
    private func makeFields(_ pairs: [(HTTPField.Name, String)]) -> HTTPFields {
        var fields = HTTPFields()
        for (name, value) in pairs {
            fields.append(HTTPField(name: name, value: value))
        }
        return fields
    }

    @Test func fields() {
        var fields = HTTPFields()
        fields[.acceptEncoding] = "gzip"
        fields.append(HTTPField(name: .acceptEncodingLower, value: "br"))
        fields.insert(HTTPField(name: .acceptEncodingMixed, value: "deflate"), at: 1)

        #expect(fields[.acceptEncoding] == "gzip, deflate, br")
        #expect(fields[values: .acceptEncodingUpper].count == 3)
    }

    @Test func contains() {
        var fields = HTTPFields()
        fields[.acceptEncoding] = "gzip"

        #expect(fields.contains(.acceptEncoding))
        #expect(fields.contains(.acceptEncodingMixed))
        #expect(fields.contains(.acceptEncodingUpper))
        #expect(!fields.contains(.accept))
    }

    @Test func fieldValue() {
        #expect(HTTPField(name: .accept, value: "   \n 😀 \t ").value == "😀")
        #expect(HTTPField(name: .accept, value: " a 😀 \t\n b \t \r ").value == "a 😀 \t  b")
        #expect(HTTPField(name: .accept, value: "").value == "")
        #expect(!HTTPField.isValidValue(" "))
        #expect(HTTPField(name: .accept, lenientValue: "  \r\n\0\t ".utf8).value == "     \t ")
    }

    @Test func request() {
        var request1 = HTTPRequest(method: .get, scheme: "https", authority: "www.example.com", path: "/")
        request1.headerFields = [
            .acceptLanguage: "en"
        ]
        var request2 = HTTPRequest(
            method: HTTPRequest.Method("GET")!,
            scheme: "https",
            authority: "www.example.com",
            path: "/"
        )
        request2.headerFields.append(HTTPField(name: .acceptLanguageUpper, value: "en"))

        #expect(request2.method == .get)
        #expect(request1 == request2)
    }

    @Test func response() {
        var response1 = HTTPResponse(status: 200)
        response1.headerFields = [
            .server: "HTTPServer/1.0",
            .contentLength: "0",
        ]

        var response2 = response1
        response2.status = .movedPermanently
        response2.headerFields.append(HTTPField(name: .location, value: "https://www.example.com/new"))

        #expect(response1.status == .ok)
        #expect(response1.status.kind == .successful)
        #expect(response1.headerFields.count == 2)

        #expect(response2.status == 301)
        #expect(response2.status.kind == .redirection)
        #expect(response2.headerFields.count == 3)
        #expect(response2.headerFields[.server] == "HTTPServer/1.0")
    }

    @Test func comparison() {
        let fields1: HTTPFields = [
            .acceptEncoding: "br",
            .acceptEncoding: "gzip",
            .accept: "*/*",
        ]
        #expect(fields1 != [:])

        let fields2: HTTPFields = [
            .acceptEncoding: "br",
            .acceptEncoding: "gzip",
            .accept: "*/*",
        ]
        #expect(fields1 == fields2)

        let fields3: HTTPFields = [
            .acceptEncoding: "br",
            .accept: "*/*",
            .acceptEncoding: "gzip",
        ]
        #expect(fields1 == fields3)

        let fields4: HTTPFields = [
            .acceptEncoding: "br",
            .accept: "*/*",
        ]
        #expect(fields1 != fields4)

        let fields5: HTTPFields = [
            .acceptEncoding: "gzip",
            .acceptEncoding: "br",
            .accept: "*/*",
        ]
        #expect(fields1 != fields5)

        let fields6: HTTPFields = [
            .acceptEncoding: "gzip",
            .acceptEncoding: "br",
            .acceptLanguage: "en",
        ]
        #expect(fields1 != fields6)
    }

    /// Reorderings that split a run of same-named fields, so a field has to pair with one that is
    /// not across from it.
    @Test func equalityWhenSameNamedFieldsAreDisplaced() {
        let a = HTTPField.Name("a")!
        let b = HTTPField.Name("b")!

        // The leading "a" is identical on both sides, and the remaining "a" is on the far side of
        // the reordered "b" in one of them.
        let dupSplitByReorder = makeFields([(a, "1"), (b, "9"), (a, "1")])
        #expect(dupSplitByReorder == makeFields([(a, "1"), (a, "1"), (b, "9")]))

        let distinctValues = makeFields([(a, "1"), (b, "2"), (a, "3")])
        #expect(distinctValues == makeFields([(a, "1"), (a, "3"), (b, "2")]))

        // Same names and same total count, but the two "a" fields are swapped, and the relative
        // order of same-named fields is significant.
        #expect(makeFields([(a, "1"), (a, "2")]) != makeFields([(a, "2"), (a, "1")]))
        #expect(makeFields([(a, "1"), (b, "1"), (a, "2")]) != makeFields([(a, "2"), (a, "1"), (b, "1")]))

        // Equal counts, but one name's run is longer on one side than on the other.
        #expect(makeFields([(a, "1"), (a, "1"), (b, "2")]) != makeFields([(a, "1"), (b, "2"), (b, "2")]))
    }

    /// A reordering where the fields `==` has set aside on one side outnumber the other side's part
    /// way through the walk.
    @Test func equalityWhenOneSideBrieflyHoldsMoreSetAsideFields() {
        let a = HTTPField.Name("a")!
        let b = HTTPField.Name("b")!
        let c = HTTPField.Name("c")!
        let d = HTTPField.Name("d")!

        let straight = makeFields([(a, "1"), (b, "2"), (c, "3"), (a, "4"), (d, "5")])
        #expect(straight == makeFields([(b, "2"), (c, "3"), (d, "5"), (a, "1"), (a, "4")]))

        // The same reordering with the two "a" fields swapped, which is not equal: the relative
        // order of the fields sharing a name is the one thing that has to match.
        #expect(straight != makeFields([(b, "2"), (c, "3"), (d, "5"), (a, "4"), (a, "1")]))
    }

    /// `isEqualByNameIndex` is a second implementation of the same question, so it has to agree with
    /// `==` on every pair, in both directions.
    @Test func equalByNameIndexAgreesWithEquality() {
        let a = HTTPField.Name("a")!
        let b = HTTPField.Name("b")!

        let lists = [
            [] as [(HTTPField.Name, String)],
            [(a, "1")],
            [(a, "1"), (b, "2")],
            [(b, "2"), (a, "1")],
            [(a, "1"), (a, "2")],
            [(a, "2"), (a, "1")],
            [(a, "1"), (b, "9"), (a, "1")],
            [(a, "1"), (a, "1"), (b, "9")],
            [(a, "1"), (a, "1"), (b, "2")],
            [(a, "1"), (b, "2"), (b, "2")],
            [(a, "1"), (b, "1"), (a, "2"), (b, "2")],
            [(a, "1"), (a, "2"), (b, "1"), (b, "2")],
            [(a, "2"), (a, "1"), (b, "1"), (b, "2")],
        ].map(makeFields)

        for lhs in lists {
            for rhs in lists {
                #expect(
                    HTTPFields.isEqualByNameIndex(lhs, rhs) == (lhs == rhs),
                    "\(Array(lhs)) vs \(Array(rhs))"
                )
            }
        }
    }

    @Test func equalityRespectsIndexingStrategyAndRawBytes() {
        // Different indexingStrategy on same-order vs reordered fields.
        let f1 = HTTPField(name: .authorization, value: "secret")
        var f2 = f1
        f2.indexingStrategy = .disallow
        let g = HTTPField(name: .accept, value: "*/*")

        var a = HTTPFields()
        a.append(f1)
        a.append(g)
        var b = HTTPFields()
        b.append(f2)
        b.append(g)
        var c = HTTPFields()
        c.append(g)
        c.append(f2)

        #expect(a != b)
        #expect(b == c)
        #expect(a != c)
        #expect(HTTPFields.isEqualByNameIndex(a, b) == (a == b))
        #expect(HTTPFields.isEqualByNameIndex(b, c) == (b == c))
        #expect(HTTPFields.isEqualByNameIndex(a, c) == (a == c))

        // Distinct non-UTF-8 raw bytes that both decode `.value` to U+FFFD.
        let b1 = HTTPField(name: .accept, value: [0x80] as [UInt8])
        let b2 = HTTPField(name: .accept, value: [0x81] as [UInt8])
        let h = HTTPField(name: .server, value: "example/1.0")

        var x = HTTPFields()
        x.append(b1)
        x.append(h)
        var y = HTTPFields()
        y.append(b2)
        y.append(h)
        var z = HTTPFields()
        z.append(h)
        z.append(b2)

        #expect(x != y)
        #expect(y == z)
        #expect(x != z)
        #expect(HTTPFields.isEqualByNameIndex(x, y) == (x == y))
        #expect(HTTPFields.isEqualByNameIndex(y, z) == (y == z))
        #expect(HTTPFields.isEqualByNameIndex(x, z) == (x == z))
    }

    /// Lists long enough and disordered enough that `==` hands off to the by-name index.
    @Test func equalityOfLongHeavilyReorderedLists() {
        func fields(_ pairs: [(String, String)]) -> HTTPFields {
            var fields = HTTPFields()
            for (name, value) in pairs {
                fields.append(HTTPField(name: HTTPField.Name(name)!, value: value))
            }
            return fields
        }
        let distinct = (1...128).map { ("n\($0)", "value\($0)") }

        // All names distinct, so reversing cannot break the order of any name's fields.
        #expect(fields(distinct) == fields(distinct.reversed()))
        #expect(fields(distinct) == fields(distinct))

        // One value differs, deep inside the reordered region.
        var oneDiffers = distinct
        oneDiffers[64] = (oneDiffers[64].0, "other")
        #expect(fields(distinct) != fields(oneDiffers.reversed()))

        // One name differs, so each list has a name the other does not.
        var oneRenamed = distinct
        oneRenamed[64] = ("other", oneRenamed[64].1)
        #expect(fields(distinct) != fields(oneRenamed.reversed()))

        // Repeated names in a long reordered list: the relative order of the repeats is what
        // matters, and reversing the whole list inverts it.
        let repeated = (1...128).map { ("n\($0 % 8)", "value\($0)") }
        #expect(fields(repeated) == fields(repeated))
        #expect(fields(repeated) != fields(repeated.reversed()))

        // Same fields, but only the differently named ones move: every name's run keeps its order.
        let grouped = (0..<8).flatMap { group in repeated.filter { $0.0 == "n\(group)" } }
        #expect(fields(repeated) == fields(grouped))
    }

    @Test func hashMatchesEqualityForSameOrder() {
        let fields1: HTTPFields = [
            .acceptEncoding: "br",
            .acceptEncoding: "gzip",
            .accept: "*/*",
        ]

        let fields2: HTTPFields = [
            .acceptEncoding: "br",
            .acceptEncoding: "gzip",
            .accept: "*/*",
        ]
        #expect(fields1 == fields2)
        #expect(fields1.hashValue == fields2.hashValue)
    }

    @Test func hashMatchesEqualityForDifferentOrder() {
        let fields1: HTTPFields = [
            .acceptEncoding: "br",
            .acceptEncoding: "gzip",
            .accept: "*/*",
        ]

        // Fields with differently named fields in a different order are equal, since the
        // relative order of same-named fields is preserved.
        let fields2: HTTPFields = [
            .acceptEncoding: "br",
            .accept: "*/*",
            .acceptEncoding: "gzip",
        ]
        #expect(fields1 == fields2)
        #expect(fields1.hashValue == fields2.hashValue)
    }

    @Test func sendable() {
        func isSendable(_ value: some Sendable) -> Bool { true }
        func isSendable(_ value: Any) -> Bool { false }

        let field: HTTPField = .init(name: .userAgent, value: "")
        let indexingStrategy: HTTPField.DynamicTableIndexingStrategy = field.indexingStrategy
        let name: HTTPField.Name = field.name
        let fields: HTTPFields = [:]
        let request: HTTPRequest = .init(method: .post, scheme: nil, authority: nil, path: nil)
        let method: HTTPRequest.Method = request.method
        let requestPseudoHeaderFields: HTTPRequest.PseudoHeaderFields = request.pseudoHeaderFields
        let response: HTTPResponse = .init(status: .ok)
        let status: HTTPResponse.Status = response.status
        let responsePseudoHeaderFields: HTTPResponse.PseudoHeaderFields = response.pseudoHeaderFields
        let http2ErrorCode: HTTP2ErrorCode = .cancel
        let http3ErrorCode: HTTP3ErrorCode = .requestCancelled
        let httpVersion: HTTPVersion = .http2

        #expect(isSendable(field))
        #expect(isSendable(indexingStrategy))
        #expect(isSendable(name))
        #expect(isSendable(fields))
        #expect(isSendable(request))
        #expect(isSendable(method))
        #expect(isSendable(requestPseudoHeaderFields))
        #expect(isSendable(response))
        #expect(isSendable(status))
        #expect(isSendable(responsePseudoHeaderFields))
        #expect(isSendable(http2ErrorCode))
        #expect(isSendable(http3ErrorCode))
        #expect(isSendable(httpVersion))
    }

    @Test func requestCoding() throws {
        let request = HTTPRequest(
            method: .put,
            scheme: "https",
            authority: "www.example.com",
            path: "/upload",
            headerFields: [
                .acceptEncoding: "br",
                .acceptEncoding: "gzip",
                .contentLength: "1024",
            ]
        )
        let encoded = try JSONEncoder().encode(request)

        let json = try JSONSerialization.jsonObject(with: encoded)
        #expect(
            json as? NSDictionary
                == [
                    "pseudoHeaderFields": [
                        ["name": ":method", "value": "PUT"],
                        ["name": ":scheme", "value": "https"],
                        ["name": ":authority", "value": "www.example.com"],
                        ["name": ":path", "value": "/upload"],
                    ],
                    "headerFields": [
                        ["name": "Accept-Encoding", "value": "br"],
                        ["name": "Accept-Encoding", "value": "gzip"],
                        ["name": "Content-Length", "value": "1024"],
                    ],
                ]
        )

        let decoded = try JSONDecoder().decode(HTTPRequest.self, from: encoded)
        #expect(request == decoded)
    }

    @Test func responseCoding() throws {
        var response = HTTPResponse(
            status: .noContent,
            headerFields: [
                .server: "HTTPServer/1.0"
            ]
        )
        response.headerFields[0].indexingStrategy = .prefer
        let encoded = try JSONEncoder().encode(response)

        let json = try JSONSerialization.jsonObject(with: encoded)
        #expect(
            json as? NSDictionary
                == [
                    "pseudoHeaderFields": [
                        ["name": ":status", "value": "204"]
                    ],
                    "reasonPhrase": "No Content",
                    "headerFields": [
                        ["name": "Server", "value": "HTTPServer/1.0", "indexingStrategy": 1]
                    ],
                ]
        )

        let decoded = try JSONDecoder().decode(HTTPResponse.self, from: encoded)
        #expect(response == decoded)
    }

    @Test func requestParsing() throws {
        let fields = [
            HTTPField(name: HTTPField.Name(parsed: ":method")!, lenientValue: "PUT".utf8),
            HTTPField(name: HTTPField.Name(parsed: ":scheme")!, lenientValue: "https".utf8),
            HTTPField(name: HTTPField.Name(parsed: ":authority")!, lenientValue: "www.example.com".utf8),
            HTTPField(name: HTTPField.Name(parsed: ":path")!, lenientValue: "/upload".utf8),
            HTTPField(name: HTTPField.Name(parsed: "content-length")!, lenientValue: "1024".utf8),
        ]
        let request = try HTTPRequest(parsed: fields)
        #expect(request.method == .put)
        #expect(request.scheme == "https")
        #expect(request.authority == "www.example.com")
        #expect(request.path == "/upload")
        #expect(request.headerFields[.contentLength] == "1024")
    }

    @Test func responseParsing() throws {
        let fields = [
            HTTPField(name: HTTPField.Name(parsed: ":status")!, lenientValue: "204".utf8),
            HTTPField(name: HTTPField.Name(parsed: "server")!, lenientValue: "HTTPServer/1.0".utf8),
        ]
        let response = try HTTPResponse(parsed: fields)
        #expect(response.status == .noContent)
        #expect(response.headerFields[.server] == "HTTPServer/1.0")
    }

    @Test func trailerFieldsParsing() throws {
        let fields = [
            HTTPField(name: HTTPField.Name(parsed: "trailer1")!, lenientValue: "value1".utf8),
            HTTPField(name: HTTPField.Name(parsed: "trailer2")!, lenientValue: "value2".utf8),
        ]
        let trailerFields = try HTTPFields(parsedTrailerFields: fields)
        #expect(trailerFields[HTTPField.Name("trailer1")!] == "value1")
        #expect(trailerFields[HTTPField.Name("trailer2")!] == "value2")
    }

    @Test func typeLayoutSize() {
        #expect(MemoryLayout<HTTPRequest>.size == MemoryLayout<AnyObject>.size * 2)
        #expect(MemoryLayout<HTTPResponse>.size == MemoryLayout<AnyObject>.size * 2)
        #expect(MemoryLayout<HTTPFields>.size == MemoryLayout<AnyObject>.size)
        #expect(MemoryLayout<HTTP2ErrorCode>.size == 4)
        #expect(MemoryLayout<HTTP3ErrorCode>.size == 8)
        #expect(MemoryLayout<HTTPVersion>.size == 1)
    }

    @Test func errorCodes() {
        #expect(HTTP2ErrorCode.cancel.description == "CANCEL (0x8)")
        #expect("\(HTTP2ErrorCode.enhanceYourCalm)" == "ENHANCE_YOUR_CALM (0xb)")
        #expect(HTTP3ErrorCode.requestCancelled.description == "H3_REQUEST_CANCELLED (0x10c)")
        #expect(HTTP3ErrorCode.qpackDecompressionFailed.description == "QPACK_DECOMPRESSION_FAILED (0x200)")

        // Codes that are not registered render as a bare hexadecimal value.
        #expect(HTTP2ErrorCode(rawValue: 0x0e).description == "0xe")
        #expect(HTTP2ErrorCode(rawValue: .max).description == "0xffffffff")
        #expect(HTTP3ErrorCode(rawValue: 0x0111).description == "0x111")

        // An HTTP/3 code is a QUIC variable-length integer, so it tops out below UInt64.max.
        let maxRawValue: UInt64 = (1 << 62) - 1
        #expect(HTTP3ErrorCode(rawValue: maxRawValue).rawValue == maxRawValue)
        #expect(HTTP3ErrorCode(rawValue: maxRawValue).description == "0x3fffffffffffffff")
    }

    @Test func httpVersions() {
        #expect(HTTPVersion.http1.description == "HTTP/1")
        #expect(HTTPVersion.http2.description == "HTTP/2")
        #expect("\(HTTPVersion.http3)" == "HTTP/3")

        #expect(HTTPVersion.http2 == .http2)
        #expect(HTTPVersion.http3 != .http2)
        #expect(Set<HTTPVersion>([.http1, .http2, .http3, .http2]).count == 3)
    }
}
