import Foundation
import Combine
import AVFoundation

/// 车站语音播报服务：调用云端 `POST /api/announcements/synthesize` 合成 WAV，
/// 用原生 `AVAudioSession`（`.playback`）+ `AVAudioPlayer` 播放。
///
/// 对照网页端 `voiceRuntime` / `playVoiceEvent` / `screenVoiceTick`：
/// - 播放与试听共用同一路播放器；每次请求递增序号，过期请求 / 播放自动作废，防止并发串音。
/// - 自动播报开关持久化到 `UserDefaults`（`stationscreen.voiceAuto`）。
/// - 去重集合 `announced` + 开启锚点 `armedAtMs` + 90 秒追赶窗口，由界面时钟每秒驱动 `tick`。
@MainActor
final class VoiceService: NSObject, ObservableObject {
    static let storageKey = "stationscreen.voiceAuto"
    static let synthesizePath = "/api/announcements/synthesize"

    @Published private(set) var enabled: Bool
    @Published private(set) var loading = false
    @Published private(set) var playing = false
    @Published private(set) var failed = false
    @Published private(set) var message = ""
    @Published private(set) var trainNo = ""
    @Published private(set) var label = ""

    private var requestSeq = 0
    private var announced = Set<String>()
    private var armedAtMs: Double
    private var player: AVAudioPlayer?
    private let urlSession: URLSession

    private struct SynthesizeRequest: Encodable {
        let scene: String
        let fields: VoiceModel.Fields
    }

    private struct SynthesizeResponse: Decodable {
        let ok: Bool?
        let url: String?
        let error: String?
    }

    private enum VoiceError: LocalizedError {
        case badURL
        case server(String)
        case http(Int)
        case badResponse
        case audio

        var errorDescription: String? {
            switch self {
            case .badURL:
                return "服务器地址无效"
            case .server(let text):
                return text
            case .http(let code):
                return "语音合成失败（HTTP \(code)）"
            case .badResponse:
                return "语音合成返回格式异常"
            case .audio:
                return "音频播放失败"
            }
        }
    }

    override init() {
        enabled = UserDefaults.standard.bool(forKey: VoiceService.storageKey)
        armedAtMs = Date().timeIntervalSince1970 * 1000
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 45
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpShouldSetCookies = false
        urlSession = URLSession(configuration: configuration)
        super.init()
    }

    var busy: Bool { loading || playing }

    // MARK: - 状态文案（对照 voiceStatusText / voiceNextText）

    func statusText(payload: TrainsResponse?) -> String {
        if loading { return message.isEmpty ? "正在合成播报…" : message }
        if playing { return "正在播报：\(label) · \(trainNo)次" }
        if failed || !message.isEmpty { return message }
        guard payload != nil else { return "等待车次数据加载…" }
        if !enabled { return "自动播报已关闭；可点车次试听。" }
        return "自动播报已开启，将按本地推算时间播放。"
    }

    func nextText(payload: TrainsResponse?, stationId: String, now: Date) -> String {
        guard let payload else { return "下一次播报：等待车次数据" }
        let nowMs = now.timeIntervalSince1970 * 1000
        let events = VoiceModel.events(for: payload, stationId: stationId, nowMs: nowMs)
        let next = VoiceModel.upcoming(events: events, announced: announced, armedAtMs: armedAtMs, nowMs: nowMs).first
        guard let next else {
            return enabled ? "今日后续暂无推算播报。" : "开启后将按计划时刻自动播报。"
        }
        let clock = BoardRules.bjClockText(next.date, seconds: false)
        return "\(enabled ? "下一次" : "开启后下一次")：\(clock) · \(next.label) · \(next.trainNo)次"
    }

    // MARK: - 开关 / 停止（对照 setVoiceEnabled / stopVoice）

    func setEnabled(_ on: Bool) {
        enabled = on
        armedAtMs = Date().timeIntervalSince1970 * 1000
        failed = false
        UserDefaults.standard.set(on, forKey: VoiceService.storageKey)
        if on {
            message = "自动播报已开启。"
        } else {
            stop(message: "自动播报已关闭。")
        }
    }

    func stop(message text: String = "已停止当前播报。") {
        requestSeq += 1
        player?.stop()
        player = nil
        loading = false
        playing = false
        failed = false
        message = text
    }

    // MARK: - 播放（对照 playVoiceEvent）

    func play(_ event: VoiceModel.Event, source: String) {
        requestSeq += 1
        let seq = requestSeq
        player?.stop()
        player = nil
        loading = true
        playing = false
        failed = false
        trainNo = event.trainNo
        label = event.label
        message = "正在合成播报…"
        Task { [weak self] in
            await self?.performPlay(event, seq: seq)
        }
    }

    private func performPlay(_ event: VoiceModel.Event, seq: Int) async {
        do {
            let remoteURL = try await synthesize(event)
            guard seq == requestSeq else { return }
            guard let audioURL = resolvedAudioURL(remoteURL) else { throw VoiceError.badURL }

            message = "正在载入：\(event.label) · \(event.trainNo)次"
            let (data, response) = try await urlSession.data(from: audioURL)
            guard seq == requestSeq else { return }
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw VoiceError.http(http.statusCode)
            }
            guard !data.isEmpty else { throw VoiceError.audio }

            try activateAudioSession()
            let audioPlayer = try AVAudioPlayer(data: data)
            audioPlayer.delegate = self
            audioPlayer.prepareToPlay()
            guard seq == requestSeq else { return }

            player = audioPlayer
            guard audioPlayer.play() else { throw VoiceError.audio }
            guard seq == requestSeq else {
                audioPlayer.stop()
                return
            }
            loading = false
            playing = true
            message = "正在播报：\(event.label) · \(event.trainNo)次"
        } catch {
            guard seq == requestSeq else { return }
            loading = false
            playing = false
            failed = true
            message = "播报不可用：\(describe(error))"
        }
    }

    private func synthesize(_ event: VoiceModel.Event) async throws -> String {
        guard let url = URL(string: APIClient.baseURLString + VoiceService.synthesizePath) else {
            throw VoiceError.badURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(
            SynthesizeRequest(scene: event.scene.rawValue, fields: event.fields)
        )

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw VoiceError.server(describeTransportError(error))
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            if let parsed = try? JSONDecoder().decode(SynthesizeResponse.self, from: data),
               let text = parsed.error, !text.isEmpty {
                throw VoiceError.server(text)
            }
            throw VoiceError.http(http.statusCode)
        }

        guard let parsed = try? JSONDecoder().decode(SynthesizeResponse.self, from: data) else {
            throw VoiceError.badResponse
        }
        if parsed.ok == true, let value = parsed.url, !value.isEmpty {
            return value
        }
        if let text = parsed.error, !text.isEmpty {
            throw VoiceError.server(text)
        }
        throw VoiceError.server("语音合成失败")
    }

    /// 云端 `url` 一般是绝对地址；若为相对路径则拼上服务器根地址。
    func resolvedAudioURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return URL(string: trimmed)
        }
        if trimmed.hasPrefix("/") {
            return URL(string: APIClient.baseURLString + trimmed)
        }
        return URL(string: APIClient.baseURLString + "/" + trimmed)
    }

    private func activateAudioSession() throws {
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playback, mode: .default, options: [])
        try audioSession.setActive(true)
    }

    private func describe(_ error: Error) -> String {
        if let localized = error as? LocalizedError, let text = localized.errorDescription, !text.isEmpty {
            return text
        }
        return error.localizedDescription
    }

    private func describeTransportError(_ error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut:
                return "语音合成请求超时，请稍后重试"
            case .notConnectedToInternet, .networkConnectionLost:
                return "网络不可用，请检查网络连接"
            case .cannotConnectToHost, .cannotFindHost:
                return "无法连接语音合成服务器"
            case .appTransportSecurityRequiresSecureConnection:
                return "ATS 阻止了 HTTP 请求"
            default:
                return urlError.localizedDescription
            }
        }
        return error.localizedDescription
    }

    // MARK: - 自动播报（对照 screenVoiceTick，由 RootView 每秒驱动）

    func tick(now: Date, payload: TrainsResponse?, stationId: String) {
        guard enabled, !loading, !playing, let payload else { return }
        let nowMs = now.timeIntervalSince1970 * 1000
        guard payload.date == BoardRules.bjDateKey(now) else { return }
        let events = VoiceModel.events(for: payload, stationId: stationId, nowMs: nowMs)
        let due = events.first { ev in
            !announced.contains(ev.key)
                && ev.atMs >= armedAtMs
                && nowMs >= ev.atMs
                && nowMs - ev.atMs <= VoiceModel.catchupMs
        }
        guard let due else { return }
        announced.insert(due.key)
        play(due, source: "auto")
    }

    // MARK: - 播放器回调

    fileprivate func handleFinished(playerID: ObjectIdentifier) {
        guard let current = player, ObjectIdentifier(current) == playerID else { return }
        guard playing || loading else { return }
        playing = false
        loading = false
        player = nil
        message = "播放完成：\(label)\(trainNo.isEmpty ? "" : " · \(trainNo)次")"
    }

    fileprivate func handleDecodeError(playerID: ObjectIdentifier) {
        guard let current = player, ObjectIdentifier(current) == playerID else { return }
        guard playing || loading else { return }
        requestSeq += 1
        playing = false
        loading = false
        failed = true
        player = nil
        message = "音频播放失败，请检查合成服务或素材后重试。"
    }
}

extension VoiceService: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            self?.handleFinished(playerID: id)
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            self?.handleDecodeError(playerID: id)
        }
    }
}
