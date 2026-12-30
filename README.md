# StationScreen-App（车站信息屏）

纯原生 **SwiftUI（iOS 17+，XcodeGen，零 WebView）** 的铁路车站旅客信息屏客户端，复刻 `http://39.106.52.177:4310/` 的「01 车站信息」「02 车站大屏」「03 运行时刻」「04 列车位置」四大板块（03 为全国铁路运行图，04 为本地演示推演，见下文）。

> **合规与免责声明**
> - **仅限个人侧载使用**，请勿直接提交 App Store。
> - 车次数据来自 **12306 微信小程序「车站大屏」接口的非官方代理**（`http://39.106.52.177:4310`），**不是铁路官方授权实时数据**，不提供正晚点、检票口或实时运行状态，接口缺失字段显示「—」。
> - 车站大屏的「上行 / 下行」按车次号末位数字奇偶推断（偶数为上行、奇数为下行）；「检票 / 候车 / 后续」按计划开点与北京时间本地推断，均非官方调度或检票状态，仅供参考。
> - 本仓库只含原创图形资源（`AppIcon-1024.png` 为脚本绘制的黑曜石 + 暖金车站信息屏图标），不含任何铁路机构标识或版权素材。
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

### 车站切换与目录

- 快捷车站按钮：**北京丰台**（默认）、**哈尔滨站** + 「全国车站」搜索选择器。
- 启动时读取 `/api/stations`（12306 车站名称字典快照，约 3423 站），可按**站名、全拼、短拼、搜索缩写、电报码、车站 id、城市**搜索并排序；目录不可用时回退内置两站。
- 记住上次选择的车站（`UserDefaults`）。

### 设置 / 关于面板

- 外观（跟随系统 / 深色 / 浅色）、启动动画（550W 片头）开关、版本、Bundle ID、最低系统；自动刷新 45 秒 / 失败重试 12 秒 / 每页 14 条 · 20 秒翻页；当前服务器 `http://39.106.52.177:4310`；全国车站目录来源与数量；ATS 说明；`01 车站语音播报` 推算规则与云端音频说明；`03 运行时刻 · 全国铁路运行图` 数据来源 / 交互 / 虚拟时钟说明；免责声明。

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
│   ├── StationScreenApp.swift        # @main App 入口（外观偏好 → preferredColorScheme，默认跟随系统）
│   ├── RootView.swift                # 根视图、原生底部 TabView（信息 / 大屏 / 时刻 / 位置）、顶部栏、车站快捷切换、片头叠加
│   ├── SplashIntroView.swift         # 「550W 站务推演」纯原生 SwiftUI 启动动画（Canvas 雷达环 + 进度条 + 跳过）
│   ├── AppStore.swift                # 状态、45 秒自动刷新 / 12 秒重试、筛选、搜索、持久化
│   ├── APIClient.swift               # /api/stations 与 /api/screen/trains 的 JSON 客户端
│   ├── Models.swift                  # 宽松解码的数据模型（Station / Train / TrainsResponse…）
│   ├── BoardRules.swift              # 北京时间、状态推断、方向奇偶、1 小时窗口、后续补足、翻页
│   ├── Theme.swift                   # 自适应双主题配色（深色黑曜石+暖金 / 浅色暖象牙白+铜金）、外观选项与面板容器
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
│   ├── SatelliteTileMap.swift        # 04 卫星底图（原生 Esri 瓦片 + 叠加层 + 署名）
│   └── SettingsView.swift            # 设置 / 关于面板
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

仓库自带 `.github/workflows/build-ipa.yml`（`workflow_dispatch` 或 push `main` 触发）：安装 XcodeGen → 检查无 WebView → 生成工程 → 校验 Info.plist 的 ATS 例外 → 编译未签名 `.app` → 打包 `StationScreen-App.ipa` → 校验 IPA 内容 → 上传 artifact `StationScreen-App-ipa`。

### 配置要点

| 项 | 值 |
| --- | --- |
| Bundle ID | `com.andy.stationscreenapp` |
| 显示名称 | 车站信息屏 |
| 版本 | 1.0.6 (7) |
| 最低 iOS | 17.0 |
| 设备 | iPhone + iPad（iPhone 支持竖屏与横屏） |
| ATS | `NSAppTransportSecurity → NSExceptionDomains → 39.106.52.177 → NSExceptionAllowsInsecureHTTPLoads = true`（仅该 IP） |
| 服务器 | `http://39.106.52.177:4310` |

> iOS 17 起 ATS 默认阻止 IP 地址的 HTTP 连接；按 Apple 文档在 `NSExceptionDomains` 中加入具体 IP 并允许 HTTP 明文，即可仅对该 IP 放行。

## 限制

- 仓库所在环境无 macOS / Xcode，未做本地编译运行测试；以 GitHub Actions 的 Xcode 编译结果为准。
- 仅限个人侧载（未签名 `.ipa` 需自备签名工具安装）。
- 车次数据完全依赖 `http://39.106.52.177:4310` 的可用性；断网 / 服务器异常时展示错误与重试提示。
