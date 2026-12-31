import Foundation

// MARK: - 站坐标仓库：运行时拉取 + 本地缓存（Caches/rail_geo_data.js）
// 不随 IPA 打包 1.66 MB 的站坐标包；只解析 RAIL_GEO_META 与 RAIL_STATION_GEO（2214 条 [lat, lon]）。

struct OfflineFileSummary {
    let exists: Bool
    let bytes: Int
    let version: String
    let builtAt: String
    let detail: String

    var sizeText: String {
        guard exists else { return "未缓存" }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

enum RailGeoRepository {
    static let sourceURL = URL(string: "http://39.106.52.177:4310/site/rail_geo_data.js")!
    static let sourcePath = "/site/rail_geo_data.js"
    static let cacheFileName = "rail_geo_data.js"

    static func cacheURL() -> URL? {
        let fm = FileManager.default
        guard let dir = fm.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return dir.appendingPathComponent(cacheFileName)
    }

    static func readCacheText() -> String? {
        guard let url = cacheURL(), let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func writeCache(_ text: String) {
        guard let url = cacheURL(), let data = text.data(using: .utf8) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func downloadText() async throws -> String {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 90
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: sourceURL)
        request.timeoutInterval = 30
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw RailGeoError.badResponse }
        guard (200..<300).contains(http.statusCode) else { throw RailGeoError.http(http.statusCode) }
        guard let text = String(data: data, encoding: .utf8), !text.isEmpty else { throw RailGeoError.encoding }
        guard text.contains("RAIL_STATION_GEO") else { throw RailGeoError.emptyPayload }
        return text
    }

    /// 手动刷新：重新下载并写回缓存，返回字节数。
    static func refreshCache() async throws -> Int {
        let text = try await downloadText()
        writeCache(text)
        return text.utf8.count
    }

    static func cacheSummary() -> OfflineFileSummary {
        guard let url = cacheURL(),
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber,
              let data = try? Data(contentsOf: url), !data.isEmpty else {
            return OfflineFileSummary(exists: false, bytes: 0, version: "—", builtAt: "—", detail: "首次进入 05 列车预警时自动下载")
        }
        let prefix = String(decoding: data.prefix(8000), as: UTF8.self)
        var version = "—"
        var builtAt = "—"
        var detail = "站坐标包"
        if let metaStr = RailGeoParser.slice(prefix, marker: RailGeoParser.metaMarker, endMarker: "\nexport const "),
           let meta = try? JSONDecoder().decode(GeoMeta.self, from: Data(metaStr.utf8)) {
            version = meta.schema ?? "station-screen.rail-geo-data.v1"
            if let b = meta.builtAt, !b.isEmpty { builtAt = RailGeoRepository.formatBuiltAt(b) }
            let stations = meta.counts?.stationsWithGeo
            detail = "站坐标 \(stations ?? 0) 站（OSM 近似，ODbL-1.0）"
        }
        return OfflineFileSummary(exists: true, bytes: size.intValue, version: version, builtAt: builtAt, detail: detail)
    }

    static func formatBuiltAt(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let tIndex = trimmed.firstIndex(of: "T") else { return trimmed }
        var body = String(trimmed[..<tIndex]) + " " + String(trimmed[trimmed.index(after: tIndex)...])
        if let plus = body.firstIndex(where: { $0 == "+" || $0 == "Z" }) {
            body = String(body[..<plus])
        }
        if body.count >= 16 { body = String(body.prefix(16)) }
        return body
    }
}

// MARK: - 线路离线包（rail_data.js）缓存摘要与刷新（复用现有 RailDataRepository）

extension RailDataRepository {
    static func cacheSummary() -> OfflineFileSummary {
        guard let url = RailDataRepository.cacheURL(),
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber,
              let data = try? Data(contentsOf: url), !data.isEmpty else {
            return OfflineFileSummary(exists: false, bytes: 0, version: "—", builtAt: "—", detail: "首次进入 03 运行时刻 / 05 列车预警时自动下载")
        }
        let prefix = String(decoding: data.prefix(8000), as: UTF8.self)
        var version = "—"
        var builtAt = "—"
        var detail = "路路通离线线路包（非官方、非实时）"
        if let metaStr = RailGeoParser.slice(prefix, marker: "export const RAIL_META = ", endMarker: "\nexport const "),
           let meta = try? JSONDecoder().decode(RailMeta.self, from: Data(metaStr.utf8)) {
            version = meta.dataVersion ?? "—"
            if let b = meta.builtAt, !b.isEmpty { builtAt = RailGeoRepository.formatBuiltAt(b) }
            if let counts = meta.counts {
                detail = "\(counts.lines ?? 0) 条线路 · \(counts.trains ?? 0) 列车次行"
            }
        }
        return OfflineFileSummary(exists: true, bytes: size.intValue, version: version, builtAt: builtAt, detail: detail)
    }

    /// 手动刷新：重新下载并写回缓存，返回字节数。
    static func refreshCache() async throws -> Int {
        let text = try await downloadText()
        writeCache(text)
        return text.utf8.count
    }
}
