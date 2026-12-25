import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case server(String)
    case http(Int, String)
    case invalidResponse(String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "服务器地址无效"
        case .server(let message):
            return message
        case .http(let code, let message):
            return message.isEmpty ? "接口返回 HTTP \(code)" : "\(message)（HTTP \(code)）"
        case .invalidResponse(let message):
            return message
        case .transport(let message):
            return message
        }
    }
}

/// 访问车站信息屏服务器的轻量 JSON 客户端。
/// 仅请求 `http://39.106.52.177:4310` 的 `/api/stations` 与 `/api/screen/trains`。
struct APIClient {
    static let baseURLString = "http://39.106.52.177:4310"

    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 25
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpShouldSetCookies = false
        session = URLSession(configuration: configuration)
    }

    func fetchStations() async throws -> StationsResponse {
        let url = try makeURL(path: "/api/stations", query: [])
        return try await get(url: url)
    }

    func fetchTrains(stationID: String) async throws -> TrainsResponse {
        let stamp = String(Int(Date().timeIntervalSince1970 * 1000))
        let url = try makeURL(
            path: "/api/screen/trains",
            query: [
                URLQueryItem(name: "station", value: stationID),
                URLQueryItem(name: "_", value: stamp)
            ]
        )
        return try await get(url: url)
    }

    private func makeURL(path: String, query: [URLQueryItem]) throws -> URL {
        guard var components = URLComponents(string: APIClient.baseURLString) else {
            throw APIError.invalidURL
        }
        components.path = path
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { throw APIError.invalidURL }
        return url
    }

    private func get<T: Decodable>(url: URL) async throws -> T {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.transport(describeTransportError(error))
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw APIError.http(http.statusCode, body.isEmpty ? "" : String(body.prefix(160)))
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.invalidResponse("接口返回格式异常：\(error.localizedDescription)")
        }
    }

    private func describeTransportError(_ error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut:
                return "请求超时，请检查网络或稍后重试"
            case .notConnectedToInternet, .networkConnectionLost:
                return "网络不可用，请检查网络连接"
            case .cannotConnectToHost, .cannotFindHost:
                return "无法连接车站数据服务器"
            case .appTransportSecurityRequiresSecureConnection:
                return "ATS 阻止了 HTTP 请求"
            default:
                return urlError.localizedDescription
            }
        }
        return error.localizedDescription
    }
}
