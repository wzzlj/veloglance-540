# VeloGlance 540 `v2.4.0`

专为 **Garmin Edge 540**（`246 × 322 px` 64 色 MIP 反射屏）打造的高对比度 Connect IQ 全屏数据字段（Complex DataField）。围绕 **35 km/h 强光一瞥即读、纯白无卡片赛车斜体排印（7.5° Barlow Bold Italic）、自动公/英制单位与跨地区像素级一致** 设计，涵盖顶栏实时速度色带、`1s / 3s / 10s / 30s` 68 px 巨幅功率主区、W′ 无氧余额、ClimbPro 坡度楔形、心电波形 5 色心形、Z5 红区告警与气压海拔。

> A Garmin **Edge 540** (`246 × 322 px`, 64-color reflective MIP) Connect IQ Complex DataField featuring a deckless pure-white motorsport-italic design powered by 9 zero-clip 7.5° Barlow Bold Italic BMFonts, automatic Metric/Statute unit adaptation (`km/h · km · m` & `mph · mi · ft`), 2px live-speed accent bar, Zwift-style 6-zone stacked power time bar, floating 36s HR trend sparkline, selectable `1s / 3s / 10s / 30s` power windows, exact 64-color MIP Day/Night palettes, and single-glance telemetry.

---

## 核心特性 / Features

- **纯黑精简顶栏 + 2 px 斜切实时速度条**：
  - 白天 `#000000` 纯黑顶栏（`23 px`）无缝融入 Edge 540 物理黑色玻璃边框，左侧 18 px 粗斜体全尺寸当前时间（1 Hz 实时同步系统 12/24 小时制；12 小时制贴底附 8 px 小字 `AM`/`PM` 且主时钟永不缩字），右侧 `圈时间 / 骑行时间`（圈时间 `≥ 1h` 采用佳明原生左上角 8 px 上标小时 `¹04:12` 与右侧 `H:MM:SS` 一眼区分）。
  - 顶栏正下方紧贴 **2 px 右端斜切实时速度条**（`0–50 km/h` 动态比例推进），采用纯 64 色高可见亮绿（白天 `0x00FF00` / 夜间 `0x55FF55`）。
- **纯白无卡片速左坡右双区（公/英制自适应）**：
  - 左侧：`44 px` 赛车斜体 **Barlow Bold** 实时速度 + 叠排斜体 `km /h`（英制自动切 `mi /h`，分屏自动切 `mph`），正下方斜杠行 `LP / AVG`（单圈均速 / 全程均速，常规骑速保持 14 px 清晰字号，`≥ 100` 自动切整数防越界）。
  - 右侧：`24 px` 斜体坡度数字 + `%` 与 ClimbPro 风格 7 色实心斜坡楔形（`±1.0%` 平路防锯齿、`12%` 满格、25 m 距离抽稀快捷窗口、低速停走缓存过期与气压跳变过滤）。
- **无卡片 68 px 巨幅功率主区 + 30s 滚动功率 + 纯 64 色 MIP 日/夜双盘**：
  - 全屏纯白无灰卡基底，顶沿集成 **Zwift 风格 6 功率区时间堆叠状态条**（`220 × 6 px`，按 1 Hz 整秒骑行时间比例实时堆叠，未骑区间不占位，已骑保底 `3 px`、`Z6+Z7` 合并于第 6 段；当前所在区间增高至 `10 px` 并保底 `12 px` 宽，白天以 `1 px` 黑外 + `1 px` 白内双框强调、夜间以 `1 px` 纯白框强调，Auto Pause 与 0W 滑行冻结且随 `vg_ckpt_v1` 持久化）。
  - **68 px 赛车斜体主功率**：`≥ 1000 W` 冲刺自动切 `50 px` 并内置斜体悬伸防撞补偿；支持 `1s / 3s / 10s / 30s` 四档主功率平滑窗口；右侧同轴叠柱基线贴齐主功率底线，上方为专用 `barlow_zone` 斜体实心 `Z1–Z7` 徽章（夜间高亮度区间自动切黑字反差），下方紧贴斜体窗口单位（`3s W` / `30s W` 等）。区间采用 **Zwift 阈值（60/75/90/105/118% + Z7 >150%）**，白天与夜间全量色值严格落在 64 色 MIP 硬件网格 `{00, 55, AA, FF}`（白天：`Z1 0x555555` / `Z2 0x0055AA` / `Z3 0x00AA00` / `Z4 0xAA5500` / `Z5 0xFF5500` / `Z6 0xAA0000` / `Z7 0x5500AA`；告警胶囊 `0xFF0000`）。
  - **竖线分隔副行 + 微分 W′bal**：下方居中 `NP | LP | W'` 或 `NP | 30s | W'`（通过设置项 `powerSubSlot` 在**圈均功率 `LP`** 与 **30 秒滚动功率 `30s`** 间自由切换）；内置标准微分 **W′bal 无氧余额模型**（默认开启、`CP` 为 `0` 时自动跟随 `FTP = 250 W`、`W' = 20000 J`，余额 `≤ 20%` 触发 / `≥ 25%` 解除 **W4 鲜红胶囊告警**；关闭 `W'` 时自动隐藏并居中剩余两项）。
- **悬浮 36 秒心率趋势心电折线 + 对称心电心率 `/` 踏频 + Z5 红区强告警**：
  - 功率区与生理区之间取消静态灰线，升级为 **悬浮式 36 秒实时心率滚动折线图（E3）**：按当前心率区间分段着色（动态纵轴自适应、最小跨度 `20 bpm`），最右端附 1 Hz 心跳脉搏点，一眼看清飙升、稳态与回落。
  - 心率与踏频同享 **`36 px` 赛车斜体 Barlow Bold**（`≥ 200 bpm/rpm` 自动微缩防撞 `/`），中轴以 35 px 抗锯齿大斜杠 `/` 优雅分界；左侧 5 色心形内嵌 **1 px 白色心电脉冲波形**（内置防 Garmin `0xFF` 哨兵值与单调区间校验，**进入 Z5 红区自动切换鲜红反白胶囊告警**）；右侧经典静态 1:30 牙盘曲柄。
- **底部三图标竖线总览（距离 `|` 爬升 `|` 海拔）**：
  - 单行居中排布：`[路线图标] 距离 | [▲爬升图标] 总爬升 | [⛰双峰海拔图标] 当前气压海拔`（自动跟随码表公/英制设置切换 `km / m` 与 `mi / ft`），三级防撞收紧保证公/英制极端读数零粘连。
- **9 套 7.5° 斜体 BMFont 跨地区像素同构与断点持久化**：
  - 全屏全部遥测数字与标签由 9 套预烘焙 **7.5° Barlow Bold Italic** 零裁切光学比例位图字库渲染，国际版与国行 APAC Edge 540 100% 像素级一致；
  - 全部矢量多边形与时钟/时长文本复用预分配缓存，消除 1 Hz 重绘 GC 抖动；
  - NP 严格 1 Hz 整秒分桶、Auto Pause 冻结且在 `≤10 s` 时钟回扣期间仍实时更新主功率/区间；计圈均速采用同帧原子锚定、实时速度一致性过滤并随断点完整持久化历史；`W'` 支持暂停实时回血与跨重启离线回血（1–24 h 上限保护）；每 30 秒、计圈及应用退出（`onStop`）自动落盘类型校验与跨活动隔离的 `vg_ckpt_v1` `Application.Storage` 断点。

---

## v2.4 主要更新 / What's New in v2.4

- **赛车斜体无卡片视觉重塑与纯 64 色硬件对齐**：升级 `gen_bmfonts.swift` 离线烘焙 **9 套 7.5° 零裁切 Barlow Bold Italic** 位图字库（`68 / 50 / 44 / 36 / 24 / zone / sub_17 / lbl_13 / micro_8`），实现纯白无灰卡布局、顶栏 2 px 亮绿斜切实时速度条、12h `AM/PM` 与佳明上标小时圈时、**Zwift 风格 6 区时间堆叠功率条**（活跃区增高至 10 px + 白天黑外白内双框 / 夜间纯白框）、68 px 巨幅功率 + 基线贴齐 Z1–Z7 徽章、**悬浮 36 秒心率趋势心电折线**、心电波形心形 + 36 px 抗锯齿中轴大斜杠，日/夜全量色值 100% 对齐 Edge 540 64 色 MIP 硬件网格（Z3 翠绿 `0x00AA00`）。
- **公/英制自动适配与 30 秒滚动功率**：跟随系统 `distanceUnits` / `elevationUnits` 无缝切换 `km/h · km · m` 与 `mph · mi · ft`；零额外数组开销复用 NP 30s 环形缓存，新增 `10s / 30s` 主功率窗口（共支持 `1s / 3s / 10s / 30s`）及功率区副槽 `LP / 30s` 切换开关（中英双语设置项 100% 同步）。
- **严格 `typecheck=3` 模块化架构重构**：将单体视图拆分为 `TelemetrySession`（纯遥测编排与断点持久化，零 UI 依赖）、`RenderMetrics`、`VectorIcons`、`PowerDeckRenderer`、`TelemetryBands` 与薄壳 `VeloGlanceView`，全仓库单文件严控 `< 800` 行。
- **算法、配置与持久化全面加固**：持久化 Lap 2+ 有效速度累加器与待锚定态，消除重载均速塌陷；防跨活动/归零脏断点、损坏断点不降级 Lap 1、0–5s 断点正常恢复；兼容 Garmin Connect Mobile `String`/`Float` 配置同步与 `0xFF`/`NaN`/`+Inf` 传感器毛刺拦截；修复 HR Z5 `200+ bpm` 越框撞 `/` 与常规速 `LP/AVG` 过早缩字。
- **自动化质量门禁**：新增一站式本地验证脚本 `connectiq/scripts/verify.sh` 与 GitHub Actions 静态检查，覆盖 64 色网格、BMFont 图集/字形覆盖、全屏 5 区像素预算与 GEB 同构校验；全量 **32/32 Edge 540 模拟器 VM 单元测试 PASS**，严格 `-l 3 -w` 编译 **0 警告 / 0 错误**。

---

## 安装到 Edge 540 / Sideloading

1. 从 [Releases](https://github.com/wzzlj/veloglance-540/releases) 或 [`connectiq/bin/VeloGlance.prg`](connectiq/bin/VeloGlance.prg) 下载 Release 版 `VeloGlance.prg`。
2. 通过 USB 将 Edge 540 连接电脑（macOS 可使用 OpenMTP），把 `VeloGlance.prg` 复制到码表的 `Garmin/Apps/` 目录。
3. 断开连接，在码表骑行活动配置中新建 **1 栏全屏数据页**，选择 **Connect IQ → VeloGlance** 即可使用。

---

## 目录结构 / Repository Structure

```text
veloglance-540/
├── CLAUDE.md                        # GEB L1 仓库全景地图
├── .github/workflows/
│   └── static-checks.yml            # CI 静态、资源与结构门禁流水线
└── connectiq/                       # Garmin Connect IQ Monkey C 工程 (v2.4.0)
    ├── manifest.xml                 # Edge 540 目标设备，minApiLevel 4.2.0，eng & zhs
    ├── monkey.jungle                # 严格类型检查 typecheck=3，中英双语资源隔离
    ├── source/                      # 模块化视图、渲染层、TelemetrySession、四大引擎与 32 项 VM 单测
    ├── resources/                   # 英文设置项、字符串、图标与 9 套 7.5° 赛车斜体 Barlow Bold BMFont 字库
    ├── resources-zhs/               # 简体中文设置项字符串覆盖层
    ├── tools/                       # Swift CoreText 7.5° 斜体光学字距 BMFont 生成脚本与 Barlow-Bold.ttf (OFL)
    ├── scripts/
    │   └── verify.sh                # 一站式静态检查、严格编译、产物体积校验与 VM 单测门禁
    └── bin/
        └── VeloGlance.prg           # Release 侧载成品（版本化 .iq 商店包由 Releases 分发）
```

---

## 本地验证、编译与测试 / Verify, Build & Test

环境要求：**Connect IQ SDK 9.3.0+**（含 `edge540` 设备包）、**OpenJDK 21**、**Python 3**、Garmin 开发者签名私钥（`.der`）。

```bash
# 1. 运行零 SDK 静态检查（XML、双语键对等、BMFont 资源、反模式、行数与 GEB 文档同构）
bash connectiq/scripts/verify.sh --static-only

# 2. 运行完整质量门禁（静态检查 + 严格 -l 3 -w 零警告编译 + 产物体积校验 + 32 项 Edge 540 VM 单测）
SIGNING_KEY=/path/to/developer_key.der bash connectiq/scripts/verify.sh

# 3. 完整门禁并导出 Connect IQ Store .iq 发布包（connectiq/bin/VeloGlance-v2.4.0.iq）
SIGNING_KEY=/path/to/developer_key.der bash connectiq/scripts/verify.sh --package

# （可选）重新烘焙 9 套 7.5° 赛车斜体 Barlow Bold BMFont 字库（macOS Swift）
swift connectiq/tools/gen_bmfonts.swift
```
