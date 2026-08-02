import Foundation
import Testing
@testable import NextUpKit

struct GoogleDriveServiceTests {
    @Test func listExportFilesSendsFolderQueryAndBearerToken() async throws {
        var capturedRequest: URLRequest?
        let json = """
        {"files":[{"id":"f2","name":"showly_export_2.json","createdTime":"2026-08-06T10:00:00.000Z"},
                   {"id":"f1","name":"showly_export_1.json","createdTime":"2026-08-01T10:00:00.000Z"}]}
        """.data(using: .utf8)!
        let session = StubURLProtocol.makeSession { request in
            capturedRequest = request
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, json)
        }

        let service = GoogleDriveService(session: session)
        let files = try await service.listExportFiles(folderId: "FOLDER123", accessToken: "token-abc")

        #expect(files.map(\.id) == ["f2", "f1"])
        #expect(capturedRequest?.value(forHTTPHeaderField: "Authorization") == "Bearer token-abc")
        let query = capturedRequest?.url?.query?.removingPercentEncoding ?? ""
        #expect(query.contains("'FOLDER123' in parents"))
        #expect(query.contains("showly_export"))
    }

    @Test func downloadFileRequestsMediaAltAndReturnsRawBytes() async throws {
        let bytes = Data([0x7B, 0x7D])
        var capturedURL: URL?
        let session = StubURLProtocol.makeSession { request in
            capturedURL = request.url
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, bytes)
        }

        let service = GoogleDriveService(session: session)
        let data = try await service.downloadFile(id: "f1", accessToken: "token-abc")

        #expect(data == bytes)
        #expect(capturedURL?.query?.contains("alt=media") == true)
    }

    @Test func trashFileSendsPatchWithTrashedTrue() async throws {
        var capturedRequest: URLRequest?
        let session = StubURLProtocol.makeSession { request in
            capturedRequest = request
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }

        let service = GoogleDriveService(session: session)
        try await service.trashFile(id: "f1", accessToken: "token-abc")

        #expect(capturedRequest?.httpMethod == "PATCH")
        // URLSession moves a request's httpBody into httpBodyStream once it reaches
        // a URLProtocol handler, so the stub must read the stream, not `httpBody`.
        let bodyData = capturedRequest?.httpBodyStream.map { stream -> Data in
            stream.open()
            defer { stream.close() }
            var data = Data()
            let bufferSize = 1024
            var buffer = [UInt8](repeating: 0, count: bufferSize)
            while stream.hasBytesAvailable {
                let read = stream.read(&buffer, maxLength: bufferSize)
                if read > 0 { data.append(buffer, count: read) }
            }
            return data
        }
        let body = bodyData.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Bool] }
        #expect(body?["trashed"] == true)
    }

    @Test func nonSuccessStatusThrowsServerError() async throws {
        let session = StubURLProtocol.makeSession { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }

        let service = GoogleDriveService(session: session)
        await #expect(throws: APIError.self) {
            try await service.listExportFiles(folderId: "FOLDER123", accessToken: "token-abc")
        }
    }
}
