import SwiftUI

// MARK: - 03 运行时刻 / 04 列车位置：本地演示数据（对照网页端 data.js）
// 运行时刻 / 列车位置板块专用的本地演示时刻表（含模拟晚点），不来自 12306，
// 也不与大屏的真实车次联动。站点的 lat/lon 只是公开城市 / 车站位置的近似演示坐标
// （数十公里误差级别），仅用于「列车位置」卫星底图把站点放到大致位置；
// 连线是站点间直线示意，不代表实际铁路走向，更不是列车实时定位。

/// 列车运行线配色（上行冰蓝 / 下行暖金 / 环线动车冰蓝）。
enum DemoTone: String, Hashable, Codable {
    case gold
    case blue
    case ice

    var color: Color {
        switch self {
        case .gold: return Theme.toneGold
        case .blue: return Theme.toneBlue
        case .ice: return Theme.toneIce
        }
    }
}

/// 03 / 04 的快捷车站（网页端 STATIONS / STATION_IDS：仅 北京丰台 / 哈尔滨站 两站）。
struct DemoStationOption: Identifiable, Hashable {
    let id: String
    let name: String
}

/// 线路示意坐标（网页端 ROUTE_SEED[...].layout，设计坐标系内的点）。
struct DemoPoint: Hashable {
    var x: Double
    var y: Double
}

struct DemoRouteStation: Identifiable, Hashable {
    let id: String
    let name: String
    let sub: String
    let lat: Double
    let lon: Double
}

struct DemoStop: Hashable {
    let station: String
    /// 到达时刻（自 00:00 起的分钟数）；nil 表示始发站无到点。
    let arr: Int?
    /// 出发时刻（自 00:00 起的分钟数）；nil 表示终到站无开点。
    let dep: Int?
    let platform: String

    init(_ station: String, _ arr: String?, _ dep: String?, _ platform: String) {
        self.station = station
        self.arr = DemoData.toMin(arr)
        self.dep = DemoData.toMin(dep)
        self.platform = platform
    }
}

struct DemoTrain: Identifiable, Hashable {
    let id: String
    let number: String
    let type: String
    /// "up" 上行 / "down" 下行。
    let direction: String
    let tone: DemoTone
    let delay: Int
    let origin: String
    let destination: String
    let via: String
    let gate: String
    let platform: String
    let stops: [DemoStop]

    var isUp: Bool { direction == "up" }
    var directionLabel: String { isUp ? "上行" : "下行" }
}

struct DemoRoute: Identifiable, Hashable {
    let id: String
    let name: String
    let short: String
    let note: String
    let stations: [DemoRouteStation]
    let layout: [DemoPoint]
    let loop: Bool
    let trains: [DemoTrain]
}

enum DemoData {
    /// 网页端 STATION_IDS = ['fengtai', 'harbin']。
    static let stationIDs: [String] = ["fengtai", "harbin"]

    static let stations: [DemoStationOption] = [
        DemoStationOption(id: "fengtai", name: "北京丰台"),
        DemoStationOption(id: "harbin", name: "哈尔滨站")
    ]

    static func stationName(_ id: String) -> String {
        stations.first(where: { $0.id == id })?.name ?? "北京丰台"
    }

    /// "HH:MM" → 自 00:00 起的分钟数（网页端 TO_MIN）。
    static func toMin(_ value: String?) -> Int? {
        guard let value, !value.isEmpty else { return nil }
        let parts = value.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return h * 60 + m
    }

    /// 分钟数 → "HH:MM"（网页端 minuteLabel，按 24 小时循环）。
    static func minuteLabel(_ minute: Int) -> String {
        let v = ((minute % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", v / 60, v % 60)
    }

    static func routes(for stationID: String) -> [DemoRoute] {
        stationID == "harbin" ? harbinRoutes : fengtaiRoutes
    }

    // MARK: - 北京丰台

    private static let fengtaiRoutes: [DemoRoute] = [
        DemoRoute(
            id: "fg_highspeed",
            name: "京广高铁方向",
            short: "京广高铁",
            note: "北京丰台 — 石家庄 — 郑州东 — 武汉 — 长沙南 — 贵阳北",
            stations: [
                DemoRouteStation(id: "ft", name: "北京丰台", sub: "北京", lat: 39.8495, lon: 116.297),
                DemoRouteStation(id: "sjz", name: "石家庄", sub: "河北", lat: 38.014, lon: 114.494),
                DemoRouteStation(id: "zzd", name: "郑州东", sub: "河南", lat: 34.757, lon: 113.777),
                DemoRouteStation(id: "wh", name: "武汉", sub: "湖北", lat: 30.609, lon: 114.421),
                DemoRouteStation(id: "csn", name: "长沙南", sub: "湖南", lat: 28.151, lon: 113.062),
                DemoRouteStation(id: "gyb", name: "贵阳北", sub: "贵州", lat: 26.62, lon: 106.679)
            ],
            layout: [
                DemoPoint(x: 72, y: 210), DemoPoint(x: 235, y: 160), DemoPoint(x: 398, y: 218),
                DemoPoint(x: 560, y: 150), DemoPoint(x: 730, y: 205), DemoPoint(x: 910, y: 160)
            ],
            loop: false,
            trains: [
                DemoTrain(
                    id: "D967", number: "D967", type: "动车", direction: "down", tone: .gold, delay: 0,
                    origin: "北京丰台", destination: "贵阳北", via: "", gate: "27A、28A", platform: "28",
                    stops: [
                        DemoStop("北京丰台", nil, "08:25", "28"),
                        DemoStop("石家庄", "09:45", "09:48", "3"),
                        DemoStop("郑州东", "11:10", "11:13", "12"),
                        DemoStop("武汉", "13:00", "13:05", "6"),
                        DemoStop("长沙南", "14:35", "14:38", "9"),
                        DemoStop("贵阳北", "18:30", nil, "1")
                    ]
                ),
                DemoTrain(
                    id: "D968", number: "D968", type: "动车", direction: "up", tone: .blue, delay: 0,
                    origin: "贵阳北", destination: "北京丰台", via: "", gate: "—", platform: "22",
                    // 站点仍按线路顺序（北京 → 贵阳）排列，因为列车反向运行，时刻从大到小。
                    stops: [
                        DemoStop("北京丰台", "16:50", nil, "22"),
                        DemoStop("石家庄", "15:25", "15:28", "4"),
                        DemoStop("郑州东", "14:00", "14:03", "13"),
                        DemoStop("武汉", "12:05", "12:10", "7"),
                        DemoStop("长沙南", "10:30", "10:33", "10"),
                        DemoStop("贵阳北", nil, "06:50", "2")
                    ]
                ),
                DemoTrain(
                    id: "G6735", number: "G6735", type: "高铁", direction: "down", tone: .gold, delay: 0,
                    origin: "北京丰台", destination: "石家庄", via: "", gate: "14A、15A", platform: "15",
                    stops: [
                        DemoStop("北京丰台", nil, "08:20", "15"),
                        DemoStop("石家庄", "09:34", nil, "1")
                    ]
                ),
                DemoTrain(
                    id: "G6736", number: "G6736", type: "高铁", direction: "up", tone: .blue, delay: 0,
                    origin: "石家庄", destination: "北京丰台", via: "", gate: "—", platform: "20",
                    stops: [
                        DemoStop("北京丰台", "08:36", nil, "20"),
                        DemoStop("石家庄", nil, "06:55", "1")
                    ]
                )
            ]
        ),
        DemoRoute(
            id: "fg_longhai",
            name: "京广—陇海方向",
            short: "京广陇海",
            note: "北京丰台 — 石家庄 — 邯郸 — 安阳 — 新乡 — 洛阳",
            stations: [
                DemoRouteStation(id: "ft", name: "北京丰台", sub: "北京", lat: 39.8495, lon: 116.297),
                DemoRouteStation(id: "sjz", name: "石家庄", sub: "河北", lat: 38.014, lon: 114.494),
                DemoRouteStation(id: "hd", name: "邯郸", sub: "河北", lat: 36.611, lon: 114.562),
                DemoRouteStation(id: "ay", name: "安阳", sub: "河南", lat: 36.087, lon: 114.448),
                DemoRouteStation(id: "xx", name: "新乡", sub: "河南", lat: 35.3, lon: 113.927),
                DemoRouteStation(id: "ly", name: "洛阳", sub: "河南", lat: 34.593, lon: 112.464)
            ],
            layout: [
                DemoPoint(x: 90, y: 178), DemoPoint(x: 255, y: 222), DemoPoint(x: 424, y: 166),
                DemoPoint(x: 594, y: 220), DemoPoint(x: 756, y: 168), DemoPoint(x: 910, y: 212)
            ],
            loop: false,
            trains: [
                DemoTrain(
                    id: "K269", number: "K269", type: "普速", direction: "down", tone: .gold, delay: 0,
                    origin: "北京丰台", destination: "洛阳", via: "", gate: "16A、17A", platform: "16",
                    stops: [
                        DemoStop("北京丰台", nil, "09:02", "16"),
                        DemoStop("石家庄", "11:25", "11:38", "8"),
                        DemoStop("邯郸", "13:00", "13:06", "2"),
                        DemoStop("安阳", "13:50", "13:56", "4"),
                        DemoStop("新乡", "15:05", "15:10", "2"),
                        DemoStop("洛阳", "16:10", nil, "3")
                    ]
                ),
                DemoTrain(
                    id: "K270", number: "K270", type: "普速", direction: "up", tone: .blue, delay: 0,
                    origin: "洛阳", destination: "北京丰台", via: "", gate: "—", platform: "16",
                    stops: [
                        DemoStop("北京丰台", "12:55", nil, "16"),
                        DemoStop("石家庄", "10:30", "10:42", "6"),
                        DemoStop("邯郸", "09:00", "09:06", "3"),
                        DemoStop("安阳", "08:10", "08:16", "5"),
                        DemoStop("新乡", "07:05", "07:10", "3"),
                        DemoStop("洛阳", nil, "06:05", "1")
                    ]
                )
            ]
        ),
        DemoRoute(
            id: "fg_jingyuan",
            name: "京原方向",
            short: "京原",
            note: "北京丰台 — 燕山 — 十渡 — 涞源",
            stations: [
                DemoRouteStation(id: "ft", name: "北京丰台", sub: "北京", lat: 39.8495, lon: 116.297),
                DemoRouteStation(id: "ys", name: "燕山", sub: "北京", lat: 39.725, lon: 115.955),
                DemoRouteStation(id: "sd", name: "十渡", sub: "北京", lat: 39.642, lon: 115.592),
                DemoRouteStation(id: "ly", name: "涞源", sub: "河北", lat: 39.357, lon: 114.692)
            ],
            layout: [
                DemoPoint(x: 130, y: 198), DemoPoint(x: 390, y: 147),
                DemoPoint(x: 647, y: 220), DemoPoint(x: 880, y: 158)
            ],
            loop: false,
            trains: [
                DemoTrain(
                    id: "L7655", number: "L7655", type: "临客", direction: "down", tone: .gold, delay: 0,
                    origin: "北京丰台", destination: "涞源", via: "", gate: "14A、15A", platform: "15",
                    stops: [
                        DemoStop("北京丰台", nil, "08:40", "15"),
                        DemoStop("燕山", "09:41", "09:43", "2"),
                        DemoStop("十渡", "10:36", "10:38", "2"),
                        DemoStop("涞源", "12:25", nil, "3")
                    ]
                ),
                DemoTrain(
                    id: "L7656", number: "L7656", type: "临客", direction: "up", tone: .blue, delay: 0,
                    origin: "涞源", destination: "北京丰台", via: "", gate: "—", platform: "14",
                    stops: [
                        DemoStop("北京丰台", "10:18", nil, "14"),
                        DemoStop("燕山", "08:59", "09:01", "1"),
                        DemoStop("十渡", "08:08", "08:10", "1"),
                        DemoStop("涞源", nil, "06:35", "1")
                    ]
                )
            ]
        )
    ]

    // MARK: - 哈尔滨

    private static let harbinRoutes: [DemoRoute] = [
        DemoRoute(
            id: "hrb_loop",
            name: "哈尔滨环线",
            short: "环线高铁",
            note: "哈尔滨 — 牡丹江 — 佳木斯 — 哈尔滨（环线示意）",
            stations: [
                DemoRouteStation(id: "hrb", name: "哈尔滨", sub: "始发", lat: 45.76, lon: 126.631),
                DemoRouteStation(id: "mdj", name: "牡丹江", sub: "黑龙江", lat: 44.552, lon: 129.632),
                DemoRouteStation(id: "jms", name: "佳木斯", sub: "黑龙江", lat: 46.8, lon: 130.37),
                DemoRouteStation(id: "hrb_end", name: "哈尔滨", sub: "终到", lat: 45.76, lon: 126.631)
            ],
            layout: [
                DemoPoint(x: 470, y: 110), DemoPoint(x: 790, y: 296),
                DemoPoint(x: 188, y: 302), DemoPoint(x: 470, y: 110)
            ],
            loop: true,
            trains: [
                DemoTrain(
                    id: "D7933", number: "D7933", type: "环线动车", direction: "down", tone: .ice, delay: 0,
                    origin: "哈尔滨", destination: "哈尔滨", via: "牡丹江、佳木斯", gate: "1号", platform: "5",
                    stops: [
                        DemoStop("哈尔滨", nil, "08:25", "5"),
                        DemoStop("牡丹江", "10:25", "10:28", "3"),
                        DemoStop("佳木斯", "12:05", "12:08", "4"),
                        DemoStop("哈尔滨", "14:05", nil, "5")
                    ]
                ),
                DemoTrain(
                    id: "D7931", number: "D7931", type: "环线动车", direction: "down", tone: .ice, delay: 0,
                    origin: "哈尔滨", destination: "哈尔滨", via: "牡丹江、佳木斯", gate: "3号", platform: "7",
                    stops: [
                        DemoStop("哈尔滨", nil, "09:20", "7"),
                        DemoStop("牡丹江", "11:15", "11:18", "4"),
                        DemoStop("佳木斯", "13:00", "13:03", "5"),
                        DemoStop("哈尔滨", "14:55", nil, "7")
                    ]
                )
            ]
        ),
        DemoRoute(
            id: "hrb_south",
            name: "哈大方向",
            short: "哈大",
            note: "哈尔滨 — 长春西 — 沈阳北 — 大连北（方向示意）",
            stations: [
                DemoRouteStation(id: "hrb", name: "哈尔滨", sub: "黑龙江", lat: 45.76, lon: 126.631),
                DemoRouteStation(id: "ccx", name: "长春西", sub: "吉林", lat: 43.859, lon: 125.191),
                DemoRouteStation(id: "syb", name: "沈阳北", sub: "辽宁", lat: 41.817, lon: 123.433),
                DemoRouteStation(id: "dlb", name: "大连北", sub: "辽宁", lat: 39.011, lon: 121.598)
            ],
            layout: [
                DemoPoint(x: 130, y: 156), DemoPoint(x: 360, y: 223),
                DemoPoint(x: 615, y: 164), DemoPoint(x: 862, y: 230)
            ],
            loop: false,
            trains: [
                DemoTrain(
                    id: "K2624", number: "K2624", type: "普速", direction: "up", tone: .blue, delay: 0,
                    origin: "满洲里", destination: "大连", via: "", gate: "12、13", platform: "13",
                    stops: [
                        DemoStop("哈尔滨", "08:28", "08:34", "13"),
                        DemoStop("长春西", "10:10", "10:15", "4"),
                        DemoStop("沈阳北", "12:20", "12:26", "6"),
                        DemoStop("大连北", "15:40", nil, "5")
                    ]
                ),
                DemoTrain(
                    id: "K1010", number: "K1010", type: "普速", direction: "up", tone: .blue, delay: 0,
                    origin: "黑河", destination: "大连北", via: "", gate: "2、3", platform: "3",
                    stops: [
                        DemoStop("哈尔滨", "09:02", "09:08", "3"),
                        DemoStop("长春西", "10:45", "10:50", "6"),
                        DemoStop("沈阳北", "12:55", "13:01", "8"),
                        DemoStop("大连北", "16:20", nil, "7")
                    ]
                )
            ]
        )
    ]
}
