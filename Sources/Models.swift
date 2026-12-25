import Foundation

// MARK: - 宽松解码工具
// 上游为 12306 微信小程序接口的非官方代理，字段可能缺失、为 null 或类型漂移。
// 所有解码都走宽松助手，保证任何缺字段 / 空值都不会让 App 崩溃。

extension KeyedDecodingContainer {
    func decodeFlexibleString(forKey key: Key) -> String? {
        if let value = (try? decodeIfPresent(String.self, forKey: key)) ?? nil, !value.isEmpty {
            return value
        }
        if let value = (try? decodeIfPresent(Int.self, forKey: key)) ?? nil {
            return String(value)
        }
        if let value = (try? decodeIfPresent(Double.self, forKey: key)) ?? nil {
            return String(value)
        }
        if let value = (try? decodeIfPresent(Bool.self, forKey: key)) ?? nil {
            return value ? "true" : "false"
        }
        return nil
    }

    func decodeLooseString(forKey key: Key) -> String? {
        if let value = (try? decodeIfPresent(String.self, forKey: key)) ?? nil {
            return value
        }
        if let value = (try? decodeIfPresent(Int.self, forKey: key)) ?? nil {
            return String(value)
        }
        if let value = (try? decodeIfPresent(Double.self, forKey: key)) ?? nil {
            return String(value)
        }
        return nil
    }

    func decodeFlexibleInt(forKey key: Key) -> Int? {
        if let value = (try? decodeIfPresent(Int.self, forKey: key)) ?? nil {
            return value
        }
        if let value = (try? decodeIfPresent(Double.self, forKey: key)) ?? nil, value.isFinite {
            return Int(value)
        }
        if let value = (try? decodeIfPresent(String.self, forKey: key)) ?? nil {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return nil }
            if let intValue = Int(trimmed) { return intValue }
            if let doubleValue = Double(trimmed), doubleValue.isFinite { return Int(doubleValue) }
        }
        return nil
    }

    func decodeFlexibleDouble(forKey key: Key) -> Double? {
        if let value = (try? decodeIfPresent(Double.self, forKey: key)) ?? nil, value.isFinite {
            return value
        }
        if let value = (try? decodeIfPresent(Int.self, forKey: key)) ?? nil {
            return Double(value)
        }
        if let value = (try? decodeIfPresent(String.self, forKey: key)) ?? nil, let parsed = Double(value), parsed.isFinite {
            return parsed
        }
        return nil
    }

    func decodeFlexibleBool(forKey key: Key) -> Bool? {
        if let value = (try? decodeIfPresent(Bool.self, forKey: key)) ?? nil {
            return value
        }
        if let value = (try? decodeIfPresent(Int.self, forKey: key)) ?? nil {
            return value != 0
        }
        if let value = (try? decodeIfPresent(String.self, forKey: key)) ?? nil {
            let lower = value.lowercased()
            if ["true", "1", "yes"].contains(lower) { return true }
            if ["false", "0", "no"].contains(lower) { return false }
        }
        return nil
    }
}

// MARK: - 车站目录

struct Station: Identifiable, Hashable {
    let id: String
    let name: String
    let full: String
    let code: String
    let pinyin: String
    let shortPinyin: String
    let city: String
    let searchAbbr: String
    let index: Int
    let internalCode: String
    let en: String
    let bureau: String
    let isQuick: Bool

    static let quickIDs: Set<String> = ["fengtai", "harbin"]

    static let quickFallback: [Station] = [
        Station(
            id: "fengtai", name: "北京丰台", full: "北京丰台站", code: "FTP",
            pinyin: "beijingfengtai", shortPinyin: "bjft", city: "北京",
            searchAbbr: "bjt", index: 233, internalCode: "0357",
            en: "BEIJING FENGTAI", bureau: "中国铁路北京局集团", isQuick: true
        ),
        Station(
            id: "harbin", name: "哈尔滨站", full: "哈尔滨站", code: "HBB",
            pinyin: "haerbin", shortPinyin: "heb", city: "哈尔滨",
            searchAbbr: "heb", index: 73, internalCode: "0034",
            en: "HARBIN", bureau: "中国铁路哈尔滨局集团", isQuick: true
        )
    ]

    init(
        id: String, name: String, full: String, code: String,
        pinyin: String, shortPinyin: String, city: String,
        searchAbbr: String, index: Int, internalCode: String,
        en: String? = nil, bureau: String? = nil, isQuick: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.full = full
        self.code = code
        self.pinyin = pinyin
        self.shortPinyin = shortPinyin
        self.city = city
        self.searchAbbr = searchAbbr
        self.index = index
        self.internalCode = internalCode
        self.isQuick = isQuick ?? Station.quickIDs.contains(id)

        switch id {
        case "fengtai":
            self.en = en ?? "BEIJING FENGTAI"
            self.bureau = bureau ?? "中国铁路北京局集团"
        case "harbin":
            self.en = en ?? "HARBIN"
            self.bureau = bureau ?? "中国铁路哈尔滨局集团"
        default:
            self.en = en ?? (pinyin.isEmpty ? code.uppercased() : pinyin.uppercased())
            self.bureau = bureau ?? "全国车站目录 · 站名快照"
        }
    }
}

extension Station: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, name, full, code, pinyin, shortPinyin, city, searchAbbr, index, internalCode
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawID = container.decodeFlexibleString(forKey: .id) ?? ""
        let rawName = container.decodeFlexibleString(forKey: .name) ?? rawID
        let rawFull = container.decodeFlexibleString(forKey: .full)
            ?? (rawName.hasSuffix("站") ? rawName : rawName + "站")
        let rawPinyin = container.decodeFlexibleString(forKey: .pinyin) ?? ""
        let rawCode = container.decodeFlexibleString(forKey: .code) ?? ""
        let rawCity = container.decodeFlexibleString(forKey: .city) ?? ""
        let short = container.decodeFlexibleString(forKey: .shortPinyin) ?? rawPinyin
        let abbr = container.decodeFlexibleString(forKey: .searchAbbr) ?? short
        let index = container.decodeFlexibleInt(forKey: .index) ?? 999999
        let internalCode = container.decodeFlexibleString(forKey: .internalCode) ?? ""

        self.init(
            id: rawID, name: rawName, full: rawFull, code: rawCode,
            pinyin: rawPinyin, shortPinyin: short, city: rawCity,
            searchAbbr: abbr, index: index, internalCode: internalCode
        )
    }
}

struct DataSourceInfo: Decodable, Hashable {
    let name: String?
    let note: String?
    let official: Bool?
    let upstream: String?

    private enum CodingKeys: String, CodingKey {
        case name, note, official, upstream
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = container.decodeFlexibleString(forKey: .name)
        note = container.decodeFlexibleString(forKey: .note)
        official = container.decodeFlexibleBool(forKey: .official)
        upstream = container.decodeFlexibleString(forKey: .upstream)
    }
}

struct StationsResponse: Decodable {
    let ok: Bool
    let count: Int?
    let fetchedAt: String?
    let sourceName: String?
    let sha256: String?
    let fallback: Bool?
    let error: String?
    let stations: [Station]

    private enum CodingKeys: String, CodingKey {
        case ok, count, fetchedAt, source, sha256, fallback, error, stations
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ok = container.decodeFlexibleBool(forKey: .ok) ?? false
        count = container.decodeFlexibleInt(forKey: .count)
        fetchedAt = container.decodeFlexibleString(forKey: .fetchedAt)
        sha256 = container.decodeFlexibleString(forKey: .sha256)
        fallback = container.decodeFlexibleBool(forKey: .fallback)
        error = container.decodeFlexibleString(forKey: .error)

        let source: DataSourceInfo? = (try? container.decodeIfPresent(DataSourceInfo.self, forKey: .source)) ?? nil
        sourceName = source?.name

        let decoded = try? container.decodeIfPresent([Station].self, forKey: .stations)
        stations = decoded.flatMap { $0 } ?? []
    }
}

// MARK: - 车次数据

struct APIStation: Decodable, Hashable {
    let id: String?
    let name: String?
    let full: String?
    let code: String?

    private enum CodingKeys: String, CodingKey {
        case id, name, full, code
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = container.decodeFlexibleString(forKey: .id)
        name = container.decodeFlexibleString(forKey: .name)
        full = container.decodeFlexibleString(forKey: .full)
        code = container.decodeFlexibleString(forKey: .code)
    }
}

struct TrainCounts: Decodable, Hashable {
    let total: Int?
    let originating: Int?
    let terminating: Int?
    let through: Int?
    let withPlatform: Int?
    let missingPlatform: Int?
    let withArrive: Int?
    let withDepart: Int?

    private enum CodingKeys: String, CodingKey {
        case total, originating, terminating, through, withPlatform, missingPlatform, withArrive, withDepart
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        total = container.decodeFlexibleInt(forKey: .total)
        originating = container.decodeFlexibleInt(forKey: .originating)
        terminating = container.decodeFlexibleInt(forKey: .terminating)
        through = container.decodeFlexibleInt(forKey: .through)
        withPlatform = container.decodeFlexibleInt(forKey: .withPlatform)
        missingPlatform = container.decodeFlexibleInt(forKey: .missingPlatform)
        withArrive = container.decodeFlexibleInt(forKey: .withArrive)
        withDepart = container.decodeFlexibleInt(forKey: .withDepart)
    }
}

struct Train: Decodable, Hashable {
    let id: String
    let trainNo: String
    let type: String
    let typeGroup: String
    let origin: String?
    let destination: String?
    let arrive: String?
    let depart: String?
    let arriveMinute: Int?
    let departMinute: Int?
    let sortMinute: Int?
    let originAtStation: Bool
    let terminatesAtStation: Bool
    let departsNextDay: Bool
    let platform: String?
    let stationNo: String?
    let baseDatetime: String?

    private enum CodingKeys: String, CodingKey {
        case id, trainNo, type, typeGroup, origin, destination, arrive, depart
        case arriveMinute, departMinute, sortMinute
        case originAtStation, terminatesAtStation, departsNextDay
        case platform, stationNo, baseDatetime
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let number = container.decodeFlexibleString(forKey: .trainNo) ?? "—"
        trainNo = number
        id = container.decodeFlexibleString(forKey: .id) ?? number
        type = container.decodeFlexibleString(forKey: .type) ?? ""
        typeGroup = container.decodeFlexibleString(forKey: .typeGroup) ?? ""
        origin = container.decodeFlexibleString(forKey: .origin)
        destination = container.decodeFlexibleString(forKey: .destination)
        arrive = container.decodeLooseString(forKey: .arrive)
        depart = container.decodeLooseString(forKey: .depart)
        arriveMinute = container.decodeFlexibleInt(forKey: .arriveMinute)
        departMinute = container.decodeFlexibleInt(forKey: .departMinute)
        sortMinute = container.decodeFlexibleInt(forKey: .sortMinute)
        originAtStation = container.decodeFlexibleBool(forKey: .originAtStation) ?? false
        terminatesAtStation = container.decodeFlexibleBool(forKey: .terminatesAtStation) ?? false
        departsNextDay = container.decodeFlexibleBool(forKey: .departsNextDay) ?? false
        platform = container.decodeLooseString(forKey: .platform)
        stationNo = container.decodeLooseString(forKey: .stationNo)
        baseDatetime = container.decodeFlexibleString(forKey: .baseDatetime)
    }
}

struct TrainsResponse: Decodable {
    let ok: Bool
    let station: APIStation?
    let date: String
    let source: DataSourceInfo?
    let fetchedAt: String?
    let fetchedAtMs: Double?
    let cacheTtlSeconds: Int?
    let stale: Bool
    let error: String?
    let upstreamBaseDatetime: String?
    let counts: TrainCounts?
    let trains: [Train]
    let ageSeconds: Int?

    private enum CodingKeys: String, CodingKey {
        case ok, station, date, source, fetchedAt, fetchedAtMs, cacheTtlSeconds
        case stale, error, upstreamBaseDatetime, counts, trains, ageSeconds
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ok = container.decodeFlexibleBool(forKey: .ok) ?? false
        let stationValue: APIStation? = (try? container.decodeIfPresent(APIStation.self, forKey: .station)) ?? nil
        station = stationValue
        date = container.decodeFlexibleString(forKey: .date) ?? ""
        let sourceValue: DataSourceInfo? = (try? container.decodeIfPresent(DataSourceInfo.self, forKey: .source)) ?? nil
        source = sourceValue
        fetchedAt = container.decodeFlexibleString(forKey: .fetchedAt)
        fetchedAtMs = container.decodeFlexibleDouble(forKey: .fetchedAtMs)
        cacheTtlSeconds = container.decodeFlexibleInt(forKey: .cacheTtlSeconds)
        stale = container.decodeFlexibleBool(forKey: .stale) ?? false
        error = container.decodeFlexibleString(forKey: .error)
        upstreamBaseDatetime = container.decodeFlexibleString(forKey: .upstreamBaseDatetime)
        let countsValue: TrainCounts? = (try? container.decodeIfPresent(TrainCounts.self, forKey: .counts)) ?? nil
        counts = countsValue
        ageSeconds = container.decodeFlexibleInt(forKey: .ageSeconds)
        let decoded = try? container.decodeIfPresent([Train].self, forKey: .trains)
        trains = decoded.flatMap { $0 } ?? []
    }
}
