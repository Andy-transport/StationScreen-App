import SwiftUI

/// 全国车站搜索选择器：支持站名、拼音、缩写、电报码与车站 id。
struct StationPickerView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                VStack(spacing: 0) {
                    searchArea
                    if trimmedQuery.isEmpty {
                        quickArea
                    } else {
                        resultsArea(store.searchStations(trimmedQuery))
                    }
                }
            }
            .navigationTitle("全国车站")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Text("关闭")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.goldSoft)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Capsule(), tone: .selected))
                }
            }
            .toolbarBackground(Theme.panel, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .onAppear { searchFocused = true }
    }

    private var searchArea: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textMuted)
                TextField("搜索站名 / 拼音 / 缩写 / 电报码 / 车站 id", text: $query)
                    .focused($searchFocused)
                    .textFieldStyle(.plain)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(Theme.textPrimary)
                    .font(.system(size: 14))
                    .submitLabel(.search)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.goldSoft)
                            .frame(width: 26, height: 26)
                            .contentShape(Circle())
                    }
                    .buttonStyle(LiquidGlassButtonStyle(shape: Circle(), tone: .neutral))
                    .accessibilityLabel("清空搜索")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 13, style: .continuous), tone: .neutral)

            Text(directorySummary)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var directorySummary: String {
        if store.directory.loading {
            return "正在读取全国车站目录…"
        }
        var parts: [String] = []
        parts.append("全国车站目录 \(store.directory.count) 站")
        parts.append(store.directory.sourceName)
        if !store.directory.fetchedAt.isEmpty {
            parts.append("快照 \(String(store.directory.fetchedAt.prefix(10)))")
        }
        parts.append("非官方站名快照")
        return parts.joined(separator: " · ")
    }

    private var quickArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("快捷车站")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.gold)
                ForEach(store.quickStations) { station in
                    stationRow(station)
                }
                Text("输入站名、拼音、缩写（如 bjb）、电报码（如 VNP）或车站 id，搜索全国 \(store.directory.count) 站。列表最多显示 \(AppStore.stationSearchLimit) 条结果。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private func resultsArea(_ results: [Station]) -> some View {
        if results.isEmpty {
            Spacer()
            VStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.textMuted)
                Text("没有找到匹配的车站")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text("可试试站名汉字、全拼或电报码。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textMuted)
            }
            Spacer()
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(results) { station in
                        stationRow(station)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        }
    }

    private func stationRow(_ station: Station) -> some View {
        let current = station.id == store.selectedStationID
        return Button {
            store.selectStation(station.id)
            dismiss()
        } label: {
            HStack(spacing: 10) {
                SealBox(text: String((station.city.isEmpty ? station.name : station.city).prefix(1)), size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(station.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(station.city) · \(station.code) · \(station.pinyin) · \(station.id)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if current {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.gold)
                }
            }
            .padding(10)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(
            LiquidGlassButtonStyle(
                shape: RoundedRectangle(cornerRadius: 14, style: .continuous),
                tone: current ? .selected : .neutral
            )
        )
    }
}
