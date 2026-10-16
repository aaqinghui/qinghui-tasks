import Foundation
import CryptoKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct S3ConnectionConfig: Sendable, Equatable {
    public var endpoint: URL
    public var bucket: String
    public var objectKey: String
    public var region: String
    public var accessKeyId: String
    public var secretAccessKey: String

    public init(endpoint: URL, bucket: String, objectKey: String = "qinghui/tasks.json", region: String = "us-east-1", accessKeyId: String, secretAccessKey: String) {
        self.endpoint = endpoint
        self.bucket = bucket
        self.objectKey = objectKey
        self.region = region
        self.accessKeyId = accessKeyId
        self.secretAccessKey = secretAccessKey
    }
}

public enum S3SyncError: Error, LocalizedError {
    case invalidConfiguration
    case http(Int, String)
    case objectConflict
    case missingETag
    case remoteTooLarge

    public var errorDescription: String? {
        switch self {
        case .invalidConfiguration: "S3 配置无效"
        case .http(let status, let body): "S3 HTTP \(status)：\(body)"
        case .objectConflict: "S3 对象连续被其他设备修改，请稍后重试"
        case .missingETag: "S3 未返回 ETag，已停止写入以避免覆盖"
        case .remoteTooLarge: "S3 备份超过 25 MB"
        }
    }
}

public struct S3SyncClient: Sendable {
    private struct Snapshot {
        var backup: QinghuiBackup?
        var etag: String?
    }

    public let configuration: S3ConnectionConfig
    private let session: URLSession

    public init(configuration: S3ConnectionConfig, session: URLSession = .shared) {
        self.configuration = configuration
        self.session = session
    }

    public func testConnection() async throws -> String {
        guard !configuration.bucket.isEmpty, !configuration.accessKeyId.isEmpty, !configuration.secretAccessKey.isEmpty else {
            throw S3SyncError.invalidConfiguration
        }
        let snapshot = try await readObject()
        if let backup = snapshot.backup { return "S3 已连接：任务 \(backup.tasks.count) 条、清单 \(backup.projects.count) 个" }
        return "S3 已连接，备份对象尚不存在"
    }

    public func sync(local: QinghuiBackup) async throws -> QinghuiBackup {
        guard !configuration.bucket.isEmpty,
              !configuration.objectKey.isEmpty,
              !configuration.region.isEmpty,
              !configuration.accessKeyId.isEmpty,
              !configuration.secretAccessKey.isEmpty,
              ["http", "https"].contains(configuration.endpoint.scheme?.lowercased() ?? "") else {
            throw S3SyncError.invalidConfiguration
        }
        for attempt in 0..<3 {
            let snapshot = try await readObject()
            let merged = try SyncMerger.merge(local: local, remote: snapshot.backup)
            if let remote = snapshot.backup, SyncMerger.sameContent(merged, remote) { return merged }
            do {
                try await writeObject(merged, etag: snapshot.etag)
                return merged
            } catch S3SyncError.objectConflict {
                if attempt == 2 { throw S3SyncError.objectConflict }
            }
        }
        throw S3SyncError.objectConflict
    }

    private func readObject() async throws -> Snapshot {
        let request = try signedRequest(method: "GET", body: Data(), condition: nil)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw S3SyncError.http(-1, "无效响应") }
        if http.statusCode == 404 {
            let body = String(decoding: data.prefix(4096), as: UTF8.self)
            if body.contains("<Code>NoSuchBucket</Code>") { throw S3SyncError.http(404, "Bucket 不存在或无权访问") }
            return Snapshot(backup: nil, etag: nil)
        }
        guard (200..<300).contains(http.statusCode) else { throw S3SyncError.http(http.statusCode, String(decoding: data.prefix(4096), as: UTF8.self)) }
        guard data.count <= 25 * 1024 * 1024 else { throw S3SyncError.remoteTooLarge }
        guard let etag = http.value(forHTTPHeaderField: "ETag"), !etag.isEmpty else { throw S3SyncError.missingETag }
        return Snapshot(backup: try QinghuiBackup.decode(data), etag: etag)
    }

    private func writeObject(_ backup: QinghuiBackup, etag: String?) async throws {
        let body = try backup.encoded()
        guard body.count <= 25 * 1024 * 1024 else { throw S3SyncError.remoteTooLarge }
        let condition: (String, String)? = etag.map { ("if-match", $0) } ?? ("if-none-match", "*")
        let request = try signedRequest(method: "PUT", body: body, condition: condition)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw S3SyncError.http(-1, "无效响应") }
        if http.statusCode == 409 || http.statusCode == 412 { throw S3SyncError.objectConflict }
        guard (200..<300).contains(http.statusCode) else { throw S3SyncError.http(http.statusCode, String(decoding: data.prefix(4096), as: UTF8.self)) }
    }

    private func signedRequest(method: String, body: Data, condition: (String, String)?) throws -> URLRequest {
        var components = URLComponents(url: configuration.endpoint, resolvingAgainstBaseURL: false)
        guard components?.host != nil, components?.query == nil, components?.fragment == nil else { throw S3SyncError.invalidConfiguration }
        let prefix = (components?.percentEncodedPath ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let key = configuration.objectKey.split(separator: "/", omittingEmptySubsequences: false)
            .map { Self.encodePathSegment(String($0)) }.joined(separator: "/")
        guard !key.isEmpty, !key.split(separator: "/", omittingEmptySubsequences: false).contains("..") else { throw S3SyncError.invalidConfiguration }
        let bucket = Self.encodePathSegment(configuration.bucket)
        let canonicalURI = "/" + ([prefix, bucket, key].filter { !$0.isEmpty }.joined(separator: "/"))
        components?.percentEncodedPath = canonicalURI
        guard let url = components?.url else { throw S3SyncError.invalidConfiguration }

        let now = Date()
        let amzDate = Self.dateString(now, format: "yyyyMMdd'T'HHmmss'Z'")
        let day = Self.dateString(now, format: "yyyyMMdd")
        let payloadHash = Self.sha256(body)
        var headers: [String: String] = [
            "host": hostHeader(url),
            "x-amz-content-sha256": payloadHash,
            "x-amz-date": amzDate,
        ]
        if let condition { headers[condition.0] = condition.1 }
        let signedHeaderNames = headers.keys.sorted()
        let canonicalHeaders = signedHeaderNames.map { "\($0):\(Self.normalize(headers[$0] ?? ""))\n" }.joined()
        let signedHeaders = signedHeaderNames.joined(separator: ";")
        let canonicalRequest = "\(method)\n\(canonicalURI)\n\n\(canonicalHeaders)\(signedHeaders)\n\(payloadHash)"
        let scope = "\(day)/\(configuration.region)/s3/aws4_request"
        let stringToSign = "AWS4-HMAC-SHA256\n\(amzDate)\n\(scope)\n\(Self.sha256(Data(canonicalRequest.utf8)))"
        let dateKey = Self.hmac(Data(("AWS4" + configuration.secretAccessKey).utf8), Data(day.utf8))
        let regionKey = Self.hmac(dateKey, Data(configuration.region.utf8))
        let serviceKey = Self.hmac(regionKey, Data("s3".utf8))
        let signingKey = Self.hmac(serviceKey, Data("aws4_request".utf8))
        let signature = Self.hex(Self.hmac(signingKey, Data(stringToSign.utf8)))
        let authorization = "AWS4-HMAC-SHA256 Credential=\(configuration.accessKeyId)/\(scope), SignedHeaders=\(signedHeaders), Signature=\(signature)"

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue(authorization, forHTTPHeaderField: "Authorization")
        request.setValue(amzDate, forHTTPHeaderField: "x-amz-date")
        request.setValue(payloadHash, forHTTPHeaderField: "x-amz-content-sha256")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if method == "PUT" {
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        if let condition {
            request.setValue(condition.1, forHTTPHeaderField: condition.0 == "if-match" ? "If-Match" : "If-None-Match")
        }
        return request
    }

    private func hostHeader(_ url: URL) -> String {
        guard let host = url.host else { return "" }
        guard let port = url.port, port != 80 && port != 443 else { return host.lowercased() }
        return "\(host.lowercased()):\(port)"
    }

    private static func encodePathSegment(_ value: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func normalize(_ value: String) -> String {
        value.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func dateString(_ date: Date, format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    private static func sha256(_ data: Data) -> String { hex(Data(SHA256.hash(data: data))) }

    private static func hmac(_ key: Data, _ data: Data) -> Data {
        let key = SymmetricKey(data: key)
        return Data(HMAC<SHA256>.authenticationCode(for: data, using: key))
    }

    private static func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }
}
