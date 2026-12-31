# 知轨（StationScreen-App）

知轨（StationScreen-App）是纯原生 **SwiftUI（iOS 17+，XcodeGen，零 WebView）** 的铁路旅客信息客户端，复刻 `http://39.106.52.177:4310/` 的「01 车站信息」「02 车站大屏」「03 运行时刻」「04 列车位置」「05 列车预警」五大板块（03 为全国铁路运行图，04 为本地演示推演，05 为离线估算 + 本机定位预警，见下文），并提供底栏「设置」与 11 套主题配色。

> **版权**
> 知轨 版权所有
> Copyright © 2026-2027 RailMind. All rights reserved.


> **合规与免责声明**
> - **仅限个人侧载使用**，请勿直接提交 App Store。
> - 车次数据来自 **12306 微信小程序「车站大屏」接口的非官方代理**（`http://39.106.52.177:4310`），**不是铁路官方授权实时数据**，不提供正晚点、检票口或实时运行状态，接口缺失字段显示「—」。
> - 车站大屏的「上行 / 下行」按车次号末位数字奇偶推断（偶数为上行、奇数为下行）；「检票 / 候车 / 后续」按计划开点与北京时间本地推断，均非官方调度或检票状态，仅供参考。
> - 本仓库只含原创图形资源（`AppIcon-1024.png` 为脚本绘制的黑曜石 + 暖金车站信息屏图标），不含任何铁路机构标识或版权素材。
> - App 显示名称自 v1.0.7 起为「知轨」，Bundle ID 仍为 `com.andy.stationscreenapp`（可覆盖安装）。
> - 本项目为独立个人项目，与国铁集团、12306 官方无任何关联。

## 功能（v1）

### 01 车站信息

- **车站语音播报（v1.0.5）**：页面顶部的 `STATION VOICE / 车站语音播报` 卡片（`Sources/VoiceViews.swift` + `VoiceModel.swift` + `VoiceService.swift`），逐条对照网页端 `voice_model.js` 与 `voiceRuntime`：
  - 本地按计划时刻推算（标注「本地推算 · 非官方」）：**检票** 开点前 20 分、**催促** 开点前 10 分、**停止检票** 开点前 5 分、**到站** 终到按计划到点 / 过路车（非终到且有计划开点）提前 10 分作到站预告；仅使用北京时间当天的车次数据。
  - 卡片含「自动播报：开 / 关」开关（`UserDefaults` 持久化，键 `stationscreen.voiceAuto`）、当前状态、下一次播报时刻与车次（`开启后下一次：HH:mm · 场景 · 车次次` / `今日后续暂无推算播报。`）、`停止播报` 按钮与「点车次试听」提示。
  - **自动播报**：开启后以开启时刻为锚点，只在事件到点后 90 秒追赶窗口（`VOICE_CATCHUP_MS = 90_000`）内补播；去重集合避免同一事件重复触发；仅在 `01 车站信息` 页且未在合成 / 播放时触发（与网页端 `screenVoiceTick` 一致），由界面时钟每秒驱动。
  - **点车次试听**：点击任意车次行弹出「{车次} 次播报试听」Sheet，列出 `检票 / 到站 / 催促 / 停止检票` 4 个场景、推算时刻（如 `23:11 · 开点前 20 分`；无对应时刻显示「该车次无对应计划时刻」并禁用试听）、场景说明与 `试听` 按钮；底部为当前状态、`停止播报`、`关闭` 与非官方来源说明。试听不受自动播报开关限制。
  - **云端合成，不内置音频包**：`POST http://39.106.52.177:4310/api/announcements/synthesize`，请求体 `{"scene":"checkin|arrive|urge|stop","fields":{"trainNo","origin","dest","platform","through"}}`，响应 `{ok, url, meta, error}`；`url` 为绝对地址（实测形如 `http://39.106.52.177:4310/audio/station_announcements/<hash>.wav`，约 22 秒 WAV），若为相对路径则自动拼服务器根地址。
  - **原生播放**：`AVAudioSession` 设为 `.playback` + `AVAudioPlayer(data:)`（先 `URLSession` 下载整段 WAV 再播放），每次合成 / 播放递增请求序号，切换场景、停止或关闭开关时过期请求自动作废，防止并发串音。
- 顶部实时**北京时间**时钟（日期、星期、秒级走时）。
- **车站头部**：站名、英文名 · 电报码 · 所属局（如 `BEIJING FENGTAI · FTP · 中国铁路北京局集团`；其他全国车站显示 `全国车站目录 · 站名快照`）。
- **数据来源卡片**：`12306 车站大屏（微信小程序接口）`、`非官方授权 · 非官方实时数据`、`已连接上游 / 回退旧缓存`、车次日期、抓取时间与数据年龄、接口数据时间、缓存 TTL（45 秒）、下次刷新倒计时、`立即刷新` 按钮；上游失败时给出 `回退旧缓存 / 本次刷新失败` 提示。
- **统计条**：全部 / 始发 / 终到 / 经停 / 有站台 / 缺站台 / 筛选后显示。
- **搜索框**：匹配车次号、始发、终到、类型、站台。
- **属性筛选**：`全部` / `始发` / `终到` / `经停` 筛选胶囊 + `隐藏已发 / 已到` 开关。
- **车次行**：车次（等宽数字）、类型徽标、始发 → 终到、始发 / 终到 / 经停标签、到点 / 开点（跨日为 `次日`）、站台、检票口（固定 `—`，接口不提供）、状态徽标（`候车` / `即将发车` / `即将到达` / `停站中` / `已发车` / `已到达` / `—`）；整行可点，打开「{车次} 次播报试听」（无障碍标记为按钮，提示「点击打开播报试听」）。
- **刷新**：下拉刷新 + 45 秒自动刷新（与服务端缓存 TTL 一致），失败后 12 秒自动重试。
- 布局自适应：iPhone 竖屏为三行卡片；iPad / 宽屏为完整表格列。
- **液态玻璃**：全部按钮与交互控件采用自适应 Liquid Glass（iOS 26+ 系统原生 `glassEffect` / `.interactive()` 金色染色；iOS 17–25 回退为 `ultraThinMaterial` + 镜面金色描边 + 按压反馈，深浅色自动适配）。
- **底部标签栏**：使用原生 SwiftUI `TabView` 切换「车站信息 / 车站大屏」（iOS 26+ 自动呈现系统 Liquid Glass 悬浮底栏），顶部栏的 `01 / 02` 胶囊切换已移除；页面内容可滚到悬浮底栏下方并留有底部留白。
- **自动深浅模式**：默认跟随系统浅色 / 深色外观自动切换（深色：黑曜石 `#0B0D10` + 暖金 `#D8B36A`；浅色：暖象牙白 `#F5F3EE` + 白卡片 `#FFFFFF` + 铜金 `#9A7228`）；可在「设置 → 外观」选择 跟随系统 / 深色 / 浅色。
- **550W 启动动画（v1.0.3）**：冷启动时叠加网页端同款的「550W 站务推演」纯原生 SwiftUI 概念片头（`Sources/SplashIntroView.swift`，Canvas + TimelineView 矢量绘制：多层雷达刻度环与反向旋转弧线、暖金发光圆盘与铁轨 / 道岔徽标、金属渐变 `550W` 大字），约 3.4 秒进度条走满后自动淡出进入主界面，右上角「跳过片头 ↗」可立即平滑淡出；片头期间 `AppStore` 在后台照常加载车站与车次。可在「设置 → 启动动画」关闭（`@AppStorage("stationscreen.showSplash")`，默认开启）。

### 02 车站大屏

- **大屏头部**：站名 / 英文名 · 电报码 · 所属局、`旅客服务信息 / PASSENGER INFORMATION DISPLAY`、日期与实时北京时间。
- **上行 / 下行**：iPad 及横屏并排两列；iPhone 竖屏用分段开关切换单列。
- **班次规则**（与网页端 `board_model.js` 一致）：
  - 优先展示当天**计划开点**在 `[现在, 现在 + 60 分钟]` 内的车次：距开点 `≤ 15 分钟` 显示 `检票`，`> 15 分钟` 显示 `候车`；
  - 每侧窗口内车次不足 14 条时，用同一份当天数据里 `1 小时以后` 的车次补足，标记为 `后续`（仅作计划提示，不推断检票或候车）；
  - 每侧最多 40 条、每页 14 条、**20 秒自动翻页**；
  - 方向无数字可推断的车次不进入两列；接口车次日期不是北京时间当天时给出提示。
- **班级行**：计划开点（跨日标 `次日`）、车次、类型、始发 → 终到、站台、状态徽标（`检票` / `候车` / `后续`）。
- 底部翻页信息：`第 x/y 页 · 距翻页 n 秒 · 共 n 条`。

### 03 运行时刻（v1.0.6，全国铁路运行图）

- **03 运行时刻 · 全国铁路运行图（v1.0.6）**（`TimetableView.swift` + `RailDataModels.swift` + `RailDataRepository.swift`）：
  - **运行时拉取 + 本地缓存**：进入本板块时后台线程用 `URLSession` 拉取 `http://39.106.52.177:4310/site/rail_data.js`（约 3.41 MB ES Module 文本，路路通离线线路包，非官方、非实时），提取 `RAIL_META` / `RAIL_TYPE_LABELS` / `RAIL_LINES` / `RAIL_DEFAULT_LINE` 的严格 JSON 解析（659 条线路、436 条可绘、24874 条车次行），缓存到 `Caches/rail_data.js`；「刷新数据」按钮可随时重拉；失败时保留缓存并提示；**离线包不随 IPA 打包**。首次离线且无缓存时，界面显示「运行图数据加载失败」+ 重试，并**优雅回退到原有本地演示推演**（`DemoTimetableFallbackView`，即 v1.0.4/v1.0.5 的 `DemoData` / `DemoEngine` 演示运行图，含演示车站切换）。
  - **模型与口径**（与网页端 `app.js` 一致）：`displayTrainNo` 去除车次末尾表示内部时刻变体的单个大写字母，每线合并时刻变体（优先保留原表无后缀那行；京沪高速线 1210 → 1016 列）；每线独立时间域（`start = max(0, floor((min−20)/60)×60)`、`end = max(start+180, ceil((max+20)/60)×60)`）；状态机 `待发 / 候车 / 停站中 / 在途 / 已到达`；`railClockLabel`（`次日 HH:mm`）与 `railAxisClock`（`24:00+` 连续小时）；在途位置线性插值。
  - **独立虚拟时钟**：本板块独立于 01 / 02 / 04；默认当天 `08:10:00`、`1×`、运行中；`1× / 10× / 60× / 300×`、暂停 / 继续、跳转到 `HH:mm`。
  - **运行图 Canvas**（暗色 `#05090E`）：横轴沿底部为站序（按缩放 `labelEvery` 抽稀），右侧纵轴为时间向下流动；1000+ 列运行线合并路径绘制（按可见时间 / 站序裁剪、选中车次最后加粗发光）；网格步长 `[10,15,20,30,60,120,180,240,360,480,720]` 分钟；当前时刻横虚线 + `现在 HH:mm` + 已通过区段半透明遮罩 + 在途圆点（选中 5.2 / 普通 3.6）。
  - **手势与工具条**：单指拖动平移（≥5pt，自动取消跟随）、双指捏合缩放 1×–12×（以两指中点为锚点）、`跟随` / `全景` / `＋` / `－`（×1.5）与百分比显示、`线路选择`。
  - **线路选择 Sheet**：按线名或站名搜索，类别 `全部 / 高速 / 普速 / 可绘`，显示里程、站数、可绘车次数（结果超过 160 条截断提示）；切换线路重置选中为首个显示车次、清空晚点并回到全景。
  - **已选列车面板**：默认选中该线首个显示车次（京沪高速线为 `D1602`）；`SELECTED SERVICE · 已选列车`、车次、`类别 · 方向 · 线名`、首站 → 末站、状态 pill、`推演晚点 +N 分` tag、始发 / 终到 / 停站数 / 当前推算四格、`模拟晚点 +10 分` / `恢复正点`、停站时间线（含 `次日 HH:mm`，原表车次名与显示不同时给出提示）。
  - **状态持久化**（`UserDefaults` 键 `stationscreen.rail.timetable`）：选中线路、选中车次、缩放、跟随、模拟晚点；虚拟时钟每次启动从当天 08:10 开始。
  - 数据口径脚注、加载 / 失败 / 无可绘线路空态文案、meta 行（`高速 · 1318 km · 共 1016 列（原表 1210 条，已合并时刻变体）`）与图例提示均对齐网页端。

### 04 列车位置（v1.0.4，本地演示推演）

- 与网页端 `data.js` / `board_model.js` / `satellite_map.js` / `app.js` 对照的本地演示时刻表（北京丰台：京广高铁方向 / 京广—陇海方向 / 京原方向；哈尔滨站：哈尔滨环线 / 哈大方向，共 12 趟演示列车），**不来自 12306，也不与大屏真实车次联动**。
- **四个板块独立副本**：03（全国运行图）与 04 各自独立存档（`UserDefaults` JSON）与独立虚拟时钟（默认当天 08:10:00、1×），互不联动，也不影响 01 / 02 的车站选择。
- **虚拟时钟条**：日期 / 时刻、暂停 / 播放、倍速 `1× / 10× / 60× / 300×`、跳转到时刻；时钟动作（含 0.25 秒节拍换算）与网页端 `newClock / getNowMs / applyClockAction` 一致。
- **04 列车位置**（`PositionView.swift`）：
  - **线路示意**：`Canvas` 暗金风格线路示意图（`ROUTE_SEED.layout` 坐标，不按地理投影），逐秒插值列车位置与状态配色（运行中 / 停站中 / 候车 / 晚点），同站多车错开、标签贪心避让，点击列车点 / 标签选中。
  - **卫星底图**（`SatelliteTileMap.swift`）：纯原生 TileMap，按 Web Mercator 拉取公开 HTTPS `Esri World Imagery` 瓦片（`https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}`，`URLSession` + `NSCache` 内存缓存），支持拖动平移、双指捏合缩放、`＋` / `－` / `全览` 按钮；叠加近似演示坐标站点、站点间直线示意与实时列车标记，显式保留 Esri 署名 `Tiles © Esri — Source: Esri, Vantor, Earthstar Geographics, and the GIS User Community`；ATS 默认允许 HTTPS，无需定位权限。
  - 本线列车列表（有实时位置的排前）、`POSITION · 当前推断` 详情卡（状态、当前阶段、所在区间、检票口 / 站台）、`模拟晚点 +10 分` / `恢复正点`、本地推演免责说明。

### 05 列车预警（v1.0.7，对齐网页端 `#/alerts`）

- **运行时拉取 + 本地缓存**：不把 `rail_data.js`（约 3.4 MB）或 `rail_geo_data.js`（约 1.66 MB）塞进 IPA。05 复用 03 的 `RailDataRepository`（`Caches/rail_data.js`），新增 `RailGeoRepository`（`Sources/RailGeoRepository.swift`）运行时直拉 `http://39.106.52.177:4310/site/rail_geo_data.js`，只解析 `RAIL_GEO_META` 与 `RAIL_STATION_GEO`（2214 条 `[lat, lon]`），缓存到 `Caches/rail_geo_data.js`；支持手动刷新「刷新站坐标 / 刷新线路」、失败保留旧缓存并提示；设置页可查看两个离线包的大小、版本、构建时间并手动刷新。
- **本机坐标（设备软件定位）**：原生 `CoreLocation`（`CLLocationManager`），仅在用户主动点击「获取软件定位」后请求 `WhenInUse` 授权并定位一次（12 秒超时）；坐标只存内存，离开 05（未开启后台监测时）或点「清除定位」立即清空，不写入任何存档、不上传服务器。状态：未定位 / 定位中… / 已定位（5 位小数、`约 ±N 米`、取得时间（北京时间）、定位来源）/ 授权被拒绝 / 定位超时 / 设备暂不可用 / 定位失败。
- **后台预警监测（原生能力）**：默认关闭的「后台预警监测」开关；开启时请求「使用期间」定位授权与 `UNUserNotificationCenter` 本地通知授权，由系统持续定位（`UIBackgroundModes: location`，不申请「始终允许」、不接入私有 SDK、不保证锁屏 / 灵动岛展示），阈值内出现命中列车时发本地通知（标题「知轨 · 列车预警 · 距你 ≤ X km」）；拒绝通知仍可监测但无通知，拒绝定位不会启动。
- **预警阈值**：预设 `1 / 5 / 10 / 20 km`，自定义 `0.5–100 km`（步长 `0.5`），空值 / 非数字 / 越界 / 非步长均给出与网页一致的校验与钳制提示；只把 `warnKm` 持久化到 `UserDefaults`（`stationscreen.alerts.warnKm`），默认 5 km，不存坐标。
- **预警引擎**（`Sources/RailGeoModels.swift`，对照 `geo_satellite_model.js` 与 `app.js`）：
  - `geoLineEstimatedCoords`：已知 OSM 坐标 / 两已知站间按站序线性插值 / 首尾沿最近两个已知站方向外推 / 仅 1 个已知坐标的线路贴靠该点（anchor）/ 整线无已知坐标或外推越界记 missing，并累计 `stats{known, interpolate, extrapolate, anchor, estimated, missing}` 与可画 `runs`。
  - `geoLocateTrainAt`：`[-1440, 0, 1440, 2880]` 分钟跨日容差、北京时间 UTC+8；停站取站坐标，运行段两端坐标齐备才按计划时分线性插值（估算方法 known / interpolate / extrapolate / anchor / mixed）。
  - haversine（R = 6371.0088）直线距离筛选 `distanceKm ≤ warnKm + 1e-9`，同车次号去重保留最近，按线路分组（组按最近距离升序、同距按线名，首组标「最近铁路 · 优先展示」）。
  - **未定位空态**：`ALERT LIST · WAITING FOR LOCATION` / `尚未定位，暂无预警结果` / `00` + 10 项统计网格（扫描线路、车次（去重显示）显示实际值，其余 `—`，最近 `—（未定位）`）。
  - **无命中空态**：`阈值 X km 内暂无预警列车` + 扫描统计句 + 最近可估算车次说明；**命中列表**：`距你 ≤ X km 的在途估算列车` + 按线路分组 + 9 项 KV 卡片（机车 / 车底 `—`、配属 `—`、估算速度、估算里程、路线、估算坐标 DMS+估算方法（非实测）、区间、计划时刻、停站状态）+ `估算 · 非实时` 徽章 + 北京时间；点卡片可在卫星图聚焦该车次。
- **预警卫星图 · 估算位置**（`Sources/AlertsSatelliteMap.swift`）：复用 04 的 `SatelliteTileMap.swift`（Esri World Imagery 瓦片层 `TileLoader` / `SatelliteTilesLayer`，保留署名、离线明示降级）；叠加全国铁路线虚拟示意（按站序连站 + 站序估算补全）、用户定位点、haversine 阈值圆（72 点球面圆）、命中列车点与估算区间连线、无命中时的空心最近点；支持单指拖动、双指缩放、`＋` / `－` / `全览`；每秒只刷新覆盖层且不重置用户视图；未定位时不画用户点与任何列车。
- **诚实边界脚注**：完整保留网页 7 条诚实边界（第 ⑤ 条按 iOS 原生能力如实说明后台监测与本地通知，不发送远程推送）。
- **设置页（底栏第 6 格）**：Apple `Form(.insetGrouped)` 质感——11 套主题配色可视化色块网格、「界面字号」0.9–1.3× 全局缩放、「减少动效」、发车提醒提示音档位、预警阈值与后台监测摘要（点击跳到 05）、`rail_data.js` / `rail_geo_data.js` 缓存状态与大小 / 版本 / 刷新、5 个板块各自独立的二次确认重置、关于与数据边界（含版权说明）。
- **11 套主题配色**（`Sources/ThemeManager.swift`，全 App 实时生效，持久化到 `UserDefaults` 键 `stationscreen.theme`）：跟随系统（默认）/ 彩色 / 新年红金 / 浅色 / 深色 / 随站（旧）/ 丰台金黄 `#D4A017` / 冰城青蓝 `#38BDF8` / 铁路蓝 `#2563EB` / 夜间暗红 `#B91C1C` / 京张绿 `#22C55E`；站色：北京丰台 = 金黄、哈尔滨 = 冰城青蓝，其余车站按名称固定取铁路蓝 / 夜间暗红 / 京张绿之一；「新年红金」为独立节庆主题，顶部可显示细窄新年祝福条。
- **6 格紧凑液态玻璃底栏**（`RootView.swift`）：信息 / 大屏 / 时刻 / 位置 / 预警 / 设置，原生风格自定义底栏（复用 `LiquidGlass.swift` 的 `.liquidGlass(in:)`，不触碰 `GlassEffectContainer`），避免原生 `TabView` 在 iPhone 竖屏把第 6 项折进「更多」；已访问板块常驻保留状态。顶部齿轮按钮直达「设置」。
- **版本与权限**：`project.yml` 升至 `1.0.7 (8)`，显示名改为 `知轨`（Bundle ID 保持 `com.andy.stationscreenapp`），新增 `NSLocationWhenInUseUsageDescription`（简体中文说明：坐标仅本机内存用于离线估算，不上传服务器）与 `UIBackgroundModes: [location]`。

### 车站切换与目录

- 快捷车站按钮：**北京丰台**（默认）、**哈尔滨站** + 「全国车站」搜索选择器。
- 启动时读取 `/api/stations`（12306 车站名称字典快照，约 3423 站），可按**站名、全拼、短拼、搜索缩写、电报码、车站 id、城市**搜索并排序；目录不可用时回退内置两站。
- 记住上次选择的车站（`UserDefaults`）。

### 设置 / 关于面板

- 自 v1.0.7 起「设置」位于底栏第 6 格（`SettingsView.swift`，Apple `Form(.insetGrouped)` 质感），分区：
  - **外观与配色**：11 套主题配色可视化色块网格（双色 / 三色圆点预览 + 选中高亮描边，实时切换）、界面字号滑块（0.9–1.3×）、减少动效开关、「新年红金」下可开关顶部新年祝福条、启动动画（550W 片头）开关。
  - **广播与预警偏好**：发车提醒提示音档位（正常广播提示音 / 发车铃（仅前置）/ 关闭提示音，持久化 `stationscreen.voiceTone`）、预警阈值与后台监测摘要（点击跳到 05）。
  - **离线数据与缓存**：`rail_data.js` 与 `rail_geo_data.js` 的缓存状态、大小、版本、构建时间与「刷新离线数据 / 刷新站坐标」。
  - **各板块独立重置**：01 车站信息 / 02 车站大屏 / 03 运行时刻 / 04 列车位置 / 05 列车预警 各自独立重置（`confirmationDialog` 二次确认）。
  - **关于与数据边界**：名称「知轨」、版本 `1.0.7 (8)`、Bundle ID、最低系统、各板块数据来源、Esri 署名、诚实边界与免责声明、**隐私政策**与**法律声明与许可证明**两个纯原生 SwiftUI 详情页入口（`Sources/LegalViews.swift`，零 WebView，随 11 套主题自适应）、居中版权说明「知轨 版权所有 / Copyright © 2026-2027 RailMind. All rights reserved.」。

### 不包含

- 语音播报的本地音频素材包与网页端「自定义拼接」（不随 App 内置 1,165 个音频；车站语音播报改为调用云端 `/api/announcements/synthesize` 合成 WAV，断网时不可用）。
- LBJ 来车信息（电脑端 BLE 桥，不纳入本 App）。
- 任何 WebView 套壳。

## 真实接口字段（2026-12-25 于网页端检查）

### `GET /api/stations`

```json
{
  "ok": true, "schemaVersion": 1,
  "sourceUrl": "https://kyfw.12306.cn/otn/resources/js/framework/station_name.js",
  "source": {"name": "12306 车站名称字典（station_name.js）", "official": false, "note": "…"},
  "fetchedAt": "2026-12-24T18:19:35+08:00",
  "sha256": "…", "count": 3423,
  "stations": [
    {"id": "s_vap", "name": "北京北", "full": "北京北站", "code": "VAP",
     "pinyin": "beijingbei", "shortPinyin": "bjb", "city": "北京",
     "searchAbbr": "bjb", "index": 0, "internalCode": "0357"}
  ],
  "fallback": false, "error": null
}
```

其中 `fengtai`（北京丰台，FTP）与 `harbin`（哈尔滨站，HBB）是快捷站，直接存在于目录里。

### `GET /api/screen/trains?station=<id>`

```json
{
  "ok": true,
  "station": {"id": "fengtai", "name": "北京丰台", "full": "北京丰台站", "code": "FTP"},
  "date": "2026-12-25",
  "source": {"name": "12306 车站大屏（微信小程序接口）", "note": "…", "official": false,
             "upstream": "mobile.12306.cn/wxxcx/wechat/bigScreen/queryTrainByStation"},
  "fetchedAt": "2026-12-25T14:42:20+08:00", "fetchedAtMs": 1798180940536,
  "cacheTtlSeconds": 45, "stale": false, "error": null, "ageSeconds": 39,
  "upstreamNow": "1798180940321", "upstreamBaseDatetime": "2026-12-25 13:54:05.433",
  "counts": {"total": 174, "originating": 63, "terminating": 55, "through": 56,
             "withPlatform": 24, "missingPlatform": 150, "withArrive": 111, "withDepart": 119},
  "trains": [
    {"id": "490000Z3500B", "trainNo": "Z351", "type": "快速", "typeGroup": "直通",
     "origin": "青岛北", "destination": "包头", "arrive": "03:10", "depart": "03:38",
     "arriveMinute": 190, "departMinute": 218, "sortMinute": 190,
     "originAtStation": false, "terminatesAtStation": false, "departsNextDay": false,
     "platform": null, "stationNo": "08", "baseDatetime": "2026-12-25 13:52:42.331"}
  ]
}
```

`station` 参数可传全国目录里的任意 `id`（如 `s_htb` 哈尔滨北）。所有字段在客户端都按可空处理（缺失 / null / 类型漂移均不会崩溃）。

## 架构

```
StationScreen-App/
├── project.yml                       # XcodeGen 工程定义（iOS 17.0+，无第三方依赖）
├── Sources/
│   ├── StationScreenApp.swift        # @main App 入口（ThemeManager → preferredColorScheme / 减少动效）
│   ├── RootView.swift                # 根视图、6 格紧凑液态玻璃底栏（信息 / 大屏 / 时刻 / 位置 / 预警 / 设置）、顶部栏、新年祝福条、车站快捷切换、片头叠加
│   ├── SplashIntroView.swift         # 「550W 站务推演」纯原生 SwiftUI 启动动画（Canvas 雷达环 + 进度条 + 跳过）
│   ├── AppStore.swift                # 状态、45 秒自动刷新 / 12 秒重试、筛选、搜索、持久化
│   ├── APIClient.swift               # /api/stations 与 /api/screen/trains 的 JSON 客户端
│   ├── Models.swift                  # 宽松解码的数据模型（Station / Train / TrainsResponse…）
│   ├── BoardRules.swift              # 北京时间、状态推断、方向奇偶、1 小时窗口、后续补足、翻页
│   ├── Theme.swift                   # Theme 颜色实时取自 ThemeManager 调色板；面板容器与 Color(hex:) 工具
│   ├── ThemeManager.swift            # 11 套主题配色 / 站色 / 字号缩放 / 减少动效 / 新年祝福条（UserDefaults 持久化）+ Font.appSystem
│   ├── Components.swift              # 徽标、筛选胶囊、数据来源卡片等通用组件
│   ├── StationInfoView.swift         # 01 车站信息
│   ├── VoiceModel.swift              # 车站语音播报：本地推算模型（对照 voice_model.js）
│   ├── VoiceService.swift            # 车站语音播报：云端合成 + AVAudioPlayer 播放 + 自动播报调度
│   ├── VoiceViews.swift              # 车站语音播报：顶部卡片与「{车次} 次播报试听」Sheet
│   ├── ShowBoardView.swift           # 02 车站大屏（自适应并排 / 分段）
│   ├── StationPickerView.swift       # 全国车站搜索选择器
│   ├── DemoData.swift                # 03 离线回退 / 04 本地演示时刻表（routes / stations / layout / trains，对照 data.js）
│   ├── DemoEngine.swift              # 虚拟时钟、routeStatus / trainPositionInfo / diagramTimes、Web Mercator 瓦片数学
│   ├── DemoBoardStores.swift         # 03 离线回退 / 04 各自独立的存档与虚拟时钟（UserDefaults）
│   ├── DemoControls.swift            # 虚拟时钟条、车站切换、分段控件、状态胶囊、图例等
│   ├── RailDataModels.swift          # 03 全国铁路运行图：模型 / ES Module 解析 / 坐标系 / 状态机 / 时刻标签
│   ├── RailDataRepository.swift      # 03 全国运行图：URLSession 拉取 /site/rail_data.js、Caches 缓存、RailTimetableStore
│   ├── TimetableView.swift           # 03 运行时刻（全国运行图 Canvas + 手势 + 线路选择 Sheet + 已选列车详情卡）
│   ├── DemoTimetableFallback.swift   # 03 离线回退：原 v1.0.4/v1.0.5 本地演示运行图（DemoData / DemoEngine）
│   ├── PositionView.swift            # 04 列车位置（线路示意 Canvas + 详情卡 / 列表）
│   ├── SatelliteTileMap.swift        # 04 卫星底图（原生 Esri 瓦片 + 叠加层 + 署名；TileLoader / SatelliteTilesLayer 供 05 复用）
│   ├── RailGeoModels.swift           # 05 预警引擎：站序估算 / haversine / 球面阈值圆 / 在途定位 / 扫描 / 卫星场景 / rail_geo_data.js 解析
│   ├── RailGeoRepository.swift       # 05 站坐标仓库：拉取 /site/rail_geo_data.js + Caches 缓存 + 离线包摘要
│   ├── AlertsStore.swift             # 05 状态仓库：CoreLocation 一次定位 / 后台监测 / 阈值 / 每秒扫描 / 本地通知
│   ├── AlertsView.swift              # 05 列车预警页面（本机坐标 / 后台预警通知 / 阈值 / 结果与统计 / 命中卡片 / 卫星图 / 诚实边界）
│   ├── AlertsSatelliteMap.swift      # 05 预警卫星图（Esri 瓦片 + 全国铁路线虚拟示意 + 用户点 / 阈值圆 / 命中点 / 估算区间）
│   ├── SettingsView.swift            # 设置与关于（底栏第 6 格：外观配色 / 字号动效 / 广播预警 / 离线缓存 / 独立重置 / 数据边界）
│   └── LegalViews.swift              # 隐私政策与法律声明 / 许可证明（纯原生 SwiftUI Sheet）
├── Resources/
│   └── Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png  # 原创图标
├── scripts/
│   └── make_icon.py                  # Pillow 生成 1024×1024 原创图标
└── .github/workflows/build-ipa.yml   # GitHub Actions：XcodeGen + xcodebuild 未签名 IPA
```

## 构建

### 本地

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project StationScreen.xcodeproj -scheme StationScreen \
  -configuration Release -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```

### GitHub Actions

仓库自带 `.github/workflows/build-ipa.yml`（`workflow_dispatch` 或 push `main` 触发）：安装 XcodeGen → 检查无 WebView → 生成工程 → 校验 Info.plist 的显示名（知轨）、ATS 例外与定位权限说明 → 编译未签名 `.app` → 打包 `StationScreen-App.ipa` → 校验 IPA 内容（版本 `1.0.7 (8)`、不含 `rail_data.js` / `rail_geo_data.js`）→ 上传 artifact `StationScreen-App-ipa`。

### 配置要点

| 项 | 值 |
| --- | --- |
| Bundle ID | `com.andy.stationscreenapp` |
| 显示名称 | 知轨 |
| 版本 | 1.0.7 (8) |
| 最低 iOS | 17.0 |
| 设备 | iPhone + iPad（iPhone 支持竖屏与横屏） |
| ATS | `NSAppTransportSecurity → NSExceptionDomains → 39.106.52.177 → NSExceptionAllowsInsecureHTTPLoads = true`（仅该 IP） |
| 定位权限 | `NSLocationWhenInUseUsageDescription`（简体中文说明：坐标仅本机内存用于离线估算，不上传服务器） |
| 后台模式 | `UIBackgroundModes: [location]`（仅「后台预警监测」开启时启用，不申请「始终允许」） |
| 服务器 | `http://39.106.52.177:4310` |

> iOS 17 起 ATS 默认阻止 IP 地址的 HTTP 连接；按 Apple 文档在 `NSExceptionDomains` 中加入具体 IP 并允许 HTTP 明文，即可仅对该 IP 放行。

## 限制

- 仓库所在环境无 macOS / Xcode，未做本地编译运行测试；以 GitHub Actions 的 Xcode 编译结果为准。
- 仅限个人侧载（未签名 `.ipa` 需自备签名工具安装）。
- 车次数据完全依赖 `http://39.106.52.177:4310` 的可用性；断网 / 服务器异常时展示错误与重试提示。

## 版本记录（节选）

- `1.0.7 (8)`：新增 `05 列车预警`（离线估算 + 本机 CoreLocation 定位 + 后台预警本地通知 + 预警卫星图）；底栏扩为 6 格（信息 / 大屏 / 时刻 / 位置 / 预警 / 设置）；新增 11 套主题配色与专业设置页；App 显示名称改为「知轨」（Bundle ID 不变）。
- `1.0.6 (7)`：03 运行时刻升级为全国铁路运行图（`rail_data.js` 运行时拉取 + 缓存 + 离线回退）。
- `1.0.5 (6)`：01 车站语音播报。

---

知轨 版权所有
Copyright © 2026-2027 RailMind. All rights reserved.
