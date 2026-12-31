import SwiftUI

// MARK: - 设置 → 关于与数据边界：原生《隐私政策》与《法律声明 / 许可证明》详情页
// 纯原生 SwiftUI（零 WebView），颜色全部取自 Theme，随 11 套主题与深浅模式自适应。

struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        header

                        section("一、总则") {
                            paragraph("本政策适用于「知轨（RailMind）」iOS 应用（Bundle ID：com.andy.stationscreenapp）。我们重视你的隐私：本应用为独立个人开发的离线估算与参考工具，不设账号体系，不收集可识别你个人身份的信息，也不做云端用户画像。")
                        }

                        section("二、信息收集与使用") {
                            bullet("无需注册登录：本应用没有注册、登录或账号系统。")
                            bullet("无第三方广告 / 追踪 SDK：不集成广告、统计分析或跨应用追踪组件。")
                            bullet("无云端画像：不在任何服务器上建立、保存或分析你的用户画像。")
                        }

                        section("三、定位信息") {
                            paragraph("本机坐标仅在以下两种情况下通过系统 CoreLocation 获取：")
                            bullet("你在「05 列车预警」中主动点击「获取软件定位」时，请求一次「使用期间」定位（12 秒超时）；")
                            bullet("你手动开启「后台预警监测」后，由系统持续定位（依赖「使用期间」授权与系统后台定位策略）。")
                            paragraph("定位坐标仅保存在本机内存，仅用于在设备上离线计算 haversine 直线距离与估算列车预警，绝不上传至任何服务器，不写入任何持久化存储（不写入 UserDefaults、文件或缓存）。离开「05 列车预警」（未开启后台监测时）或点击「清除定位」立即清空；开启后台监测时，关闭开关或点「清除定位」同样会停止监测并清空坐标。")
                            paragraph("本机坐标是设备软件定位（系统 / 网络定位），精度取决于设备与环境，可能误差数百米到数公里；不是官方定位，也不代表你所在的车站。")
                        }

                        section("四、本地存储") {
                            paragraph("本应用仅在本机保存以下偏好与缓存，不包含你的定位坐标：")
                            bullet("UserDefaults：主题配色、界面字号、减少动效、启动动画开关、发车提醒提示音档位、预警阈值偏好，以及 01 / 02 / 04 的选定车站、线路、车次、模拟晚点与虚拟时钟等本地偏好；")
                            bullet("Caches：运行时拉取的离线时刻包 rail_data.js 与站坐标包 rail_geo_data.js，用于离线估算与运行图展示。")
                            paragraph("你可以在「设置 → 各板块独立重置」与「离线数据与缓存」中随时重置上述偏好或刷新 / 覆盖缓存；卸载应用将一并清除。")
                        }

                        section("五、网络请求") {
                            paragraph("本应用仅向以下地址发起网络请求：")
                            bullet("你当前配置的后端服务器（默认 http://39.106.52.177:4310）：车站大屏车次、车站目录、语音合成、离线数据包（rail_data.js / rail_geo_data.js）；")
                            bullet("Esri World Imagery 公开影像服务（server.arcgisonline.com）：仅在 04 / 05 卫星底图模式下请求地图瓦片。")
                            paragraph("请求中不包含你主动获取的本机定位坐标；服务器日志由其运营方按其规则处理。")
                        }

                        section("六、权限与撤回") {
                            paragraph("定位与通知权限均需你明确授权，且可随时在 iOS「设置 → 隐私与安全性」（或系统设置中的本应用页面）撤回。撤回定位权限后，「05 列车预警」无法计算本机距离与后台监测，但不影响 01 车站信息、02 车站大屏、03 运行时刻、04 列车位置的使用；撤回通知权限仅影响后台预警本地通知。")
                            paragraph("本应用不申请「始终允许」后台定位，不接入厂商私有 SDK，不发送远程推送。")
                        }

                        section("七、未成年人保护与政策更新") {
                            paragraph("本应用为通用信息工具，不面向未成年人收集任何个人信息。如本政策有更新，将在后续版本的「设置 → 隐私政策」中随附更新日期。")
                        }

                        footerBlock
                    }
                    .padding(16)
                    .frame(maxWidth: 700, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("隐私政策")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Text("完成")
                            .font(.appSystem(size: 13, weight: .semibold))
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
    }

    private var header: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("PRIVACY POLICY")
                    .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(Theme.gold)
                Text("知轨（RailMind）隐私政策")
                    .font(.appSystem(size: 20, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("应用名称：知轨（RailMind） · 更新日期：2026-12-31")
                    .font(.appSystem(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var footerBlock: some View {
        VStack(spacing: 4) {
            Text("知轨 版权所有")
                .font(.appSystem(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            Text("Copyright © 2026-2027 RailMind. All rights reserved.")
                .font(.appSystem(size: 10))
                .foregroundStyle(Theme.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .multilineTextAlignment(.center)
        .padding(.top, 8)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        Panel(padding: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.appSystem(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.gold)
                content()
            }
        }
    }

    private func paragraph(_ text: String) -> some View {
        Text(text)
            .font(.appSystem(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 5) {
            Text("•")
                .font(.appSystem(size: 12, weight: .semibold))
                .foregroundStyle(Theme.gold)
            Text(text)
                .font(.appSystem(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct LegalNoticeView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        header

                        section("一、版权归属") {
                            centeredCopyright
                        }

                        section("二、非官方声明") {
                            paragraph("本应用「知轨（RailMind）」为独立个人开发的信息参考工具，与国铁集团、中国铁路 12306、各铁路局集团公司或任何官方铁路机构无隶属、合作、授权或其他关联关系；不使用任何铁路机构标识，也不代表任何官方立场。")
                        }

                        section("三、数据与估算免责") {
                            bullet("本应用中的时刻、站序、列车位置、速度、里程与预警结果均由离线计划数据估算推演（部分基于 OSM 近似站坐标与站序插值 / 外推补全），不是实时数据，非官方、非保证；")
                            bullet("列车位置、预警范围与距离等仅用于参考与提醒，不作为出行决策、调度或人身安全的唯一依据；")
                            bullet("检票、候车、正晚点、临时停运、加开与发车信息一律以车站现场、铁路工作人员及官方公告为准；")
                            bullet("因列车调度调整、临时停运、加开或离线数据未覆盖造成的差异，本应用不承担由此产生的任何责任。")
                        }

                        section("四、开源与数据署名") {
                            bullet("站坐标：来自开源项目 @railroute-ts/china 收录的 OpenStreetMap 公开近似坐标（ODbL-1.0）。© OpenStreetMap contributors。站坐标仅为近似位置，不是精确线路走向；")
                            bullet("卫星底图：Esri World Imagery 公开影像服务。Tiles © Esri — Source: Esri, Vantor, Earthstar Geographics, and the GIS User Community；")
                            bullet("离线时刻 / 里程：来自第三方路路通离线数据包（非官方、非实时），没有开行日期校验，不代表当日实际开行；本应用不编造机车 / 车底、配属等离线数据中不存在的字段；")
                            bullet("本应用为纯原生 SwiftUI 实现，零 WebView 套壳，未内置上述第三方数据文件（运行时按需拉取并缓存）。")
                        }

                        section("五、使用限制") {
                            paragraph("本应用仅限个人侧载与个人学习参考使用，不用于任何商业运营或对外提供公共服务；不得移除署名、不得以官方名义传播。")
                        }

                        footerBlock
                    }
                    .padding(16)
                    .frame(maxWidth: 700, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("法律声明与许可证明")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Text("完成")
                            .font(.appSystem(size: 13, weight: .semibold))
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
    }

    private var header: some View {
        Panel(padding: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("LEGAL NOTICE & LICENSES")
                    .font(.appSystem(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(Theme.gold)
                Text("法律声明与许可证明")
                    .font(.appSystem(size: 20, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("适用于「知轨（RailMind）」iOS 应用 · 更新日期：2026-12-31")
                    .font(.appSystem(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var centeredCopyright: some View {
        VStack(spacing: 3) {
            Text("知轨 版权所有")
                .font(.appSystem(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text("Copyright © 2026-2027 RailMind. All rights reserved.")
                .font(.appSystem(size: 11))
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .multilineTextAlignment(.center)
        .padding(.vertical, 4)
    }

    private var footerBlock: some View {
        VStack(spacing: 4) {
            Text("知轨 版权所有")
                .font(.appSystem(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            Text("Copyright © 2026-2027 RailMind. All rights reserved.")
                .font(.appSystem(size: 10))
                .foregroundStyle(Theme.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .multilineTextAlignment(.center)
        .padding(.top, 8)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        Panel(padding: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.appSystem(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.gold)
                content()
            }
        }
    }

    private func paragraph(_ text: String) -> some View {
        Text(text)
            .font(.appSystem(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 5) {
            Text("•")
                .font(.appSystem(size: 12, weight: .semibold))
                .foregroundStyle(Theme.gold)
            Text(text)
                .font(.appSystem(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
