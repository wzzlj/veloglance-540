# VeloGlance 540 `v2.3.0`
<img width="494" height="686" alt="image" src="https://github.com/user-attachments/assets/eb445c90-a980-4613-80e3-a84751eec964" />

专为 **Garmin Edge 540**（`246 × 322 px` MIP 反射屏）打造的高对比度 Connect IQ 全屏数据字段（Complex DataField）。围绕 **35 km/h 强光一瞥即读、零多余框线、全屏斜杠韵律与光学字距排印** 设计，涵盖功率浮雕座舱、W′ 无氧余额、ClimbPro 风格坡度楔形、心率 5 色区号心形、Z5 红区生理告警与海拔高度。

> A Garmin **Edge 540** (`246 × 322 px`) Connect IQ Complex DataField built for high-contrast sunlight legibility on MIP reflective displays, featuring optical-proportional Barlow Bold bitmap numerals, MIP-native dark power zones, and single-glance telemetry.

---

## 核心特性 / Features

- **曜石黑精简顶栏**：白天 `#111111` 曜石黑底融入 Edge 540 物理黑色玻璃边框（高度紧收至 `~24 px`，字号 `17 px` Bold 清晰利落）；左侧当前时间（`HH:MM`，自动跟随 12/24 小时制），右侧 `圈时间 / 骑行时间`（如 `4:04 / 0:42:18`），全宽防碰撞保护。
- **速左坡右无框双区（取消 D3 状态条）**：
  - 左侧：`42 px` 光学字距 **Barlow Bold** 实时速度 + 基线齐平 `km /h`，正下方单行斜杠 `LP / AVG`（单圈均速 / 全程均速）。
  - 右侧：`22 px` 光学字距坡度数字 + `%` 与 ClimbPro 风格 7 色实心斜坡楔形（`±1.0%` 平路防锯齿、`12%` 满格、25 m 快捷窗口与气压跳变过滤），左右纯留白分界、零竖线。
- **浮雕功率座舱卡 + MIP 原生深色区间盘**：
  - 温润浅灰圆角浮雕底块（`#F2F2EE` / 夜间 `#16161A`，零描边、零内部横线），顶沿集成 7 段 Z1–Z7 P2 区间条（灰 `4 px` / 激活 `12 px`）。
  - **整组光学居中主功率**：`60 px` 光学字距 Barlow Bold 功率数字（`≥ 1000 W` 冲刺自动切 `48 px` 永不撞字）与右侧**同轴叠柱**（上实心 `Z1–Z7` 区间徽章、下 `3s W` / `1s W`）整体围绕中轴居中；白天采用强光高对比 **MIP 原生深色区间盘**（`Z1 0x555555` / `Z2 0x0055AA` / `Z3 0x007722` / `Z4 0xAA5500` / `Z5 0xCC3300` / `Z6 0xAA0000` / `Z7 0x660088`），夜间自动切换高亮度色盘。
  - 下方居中单行斜杠 `NP / LP / W'`：内置标准微分 **W′bal 无氧余额模型**（默认开启、`CP` 自动跟随 `FTP = 250 W`、`W' = 20000 J`，余额 `≤ 20%` 触发 **W4 红底白字胶囊告警**；关闭 `W'` 时自动隐藏并居中剩余两项）。
- **对称心率 × 踏频 + Z5 红区生理强告警**：
  - 心率与踏频均采用 `30 px` 光学字距 Barlow Bold，共享同一水平基线与左右对称视觉权重；
  - 左侧圆润稳显 5 色心形内嵌白色实时心率区号（`1–5`），内置防 Garmin `0xFF` 异常档案单调校验；**进入 Z5 红区时自动切换对称红底反白胶囊告警**；右侧经典静态单臂曲柄。
- **底部三图标单行斜杠总览（距离 / 爬升 / 海拔）**：
  - 单行 `16 px` 居中排布：`[路线图标] 距离 / [▲爬升图标] 总爬升 / [⛰双峰海拔图标] 当前气压海拔`（原生读取 `info.altitude`），内置三级防撞收紧机制，百公里 + 千米爬升 + 四位海拔仍清晰不粘连。
- **跨地区字库同构与断点持久化**：
  - 通过预烘焙的 5 套开源 **Barlow Bold** 光学字距位图字库，确保国际版与国行 APAC Edge 540 核心数字 100% 像素级一致；
  - NP 严格整秒分桶、Auto Pause 冻结并免疫 `≤10 s` 时钟回扣与短暂丢包；`W'` 支持自动/手动暂停按真实时间 `0 W` 回血；每 30 秒及计圈自动落盘 `Application.Storage` 断点，中途重载无感恢复。

---

## v2.3 主要更新 / What's New in v2.3

- **工业级视觉重构与强光可读性跃升**：
  - 纯白 MIP 白天基底（`0xFFFFFF` / `0x000000`）+ 压暗高饱和 MIP 原生深色白天区间盘 + 独立高亮度夜间区间盘；
  - 5 套开源 **Barlow Bold 光学比例字距位图字库**（`60 / 48 / 42 / 30 / 22`），根除国行 APAC 细字差异与 `1` 两侧巨缝；
  - 精简 **曜石黑 17 px 顶栏（~24 px 高）**、**移除 D3 速度状态条**释放 ~20 px 纵深、**速左坡右无框排布**、**功率浮雕座舱卡（整组光学居中 + `Z` 徽章与 `3s W` 严密同轴 + 4 位冲刺防撞）**；
  - **Z5 心率红底反白对称胶囊告警** + 对称 `30 px` 心率/踏频；
  - **底栏重构为三图标斜杠格式**：移除圈距离与圈爬升，新增原生气压海拔高度（`距离 / 爬升 / 海拔`）。
- 全部 **8/8 Edge 540 模拟器 VM 单元测试 PASS**，Release 编译 **0 警告 / 0 错误**。

---

## 安装到 Edge 540 / Sideloading

1. 从 [Releases](https://github.com/wzzlj/veloglance-540/releases) 或 [`connectiq/bin/VeloGlance.prg`](connectiq/bin/VeloGlance.prg) 下载 Release 版 `VeloGlance.prg`（37 KB）。
2. 通过 USB 将 Edge 540 连接电脑（macOS 可使用 OpenMTP），把 `VeloGlance.prg` 复制到码表的 `Garmin/Apps/` 目录。
3. 断开连接，在码表骑行活动配置中新建 **1 栏全屏数据页**，选择 **Connect IQ → VeloGlance** 即可使用。

---

## 目录结构 / Repository Structure

```text
veloglance-540/
├── connectiq/                       # Garmin Connect IQ Monkey C 工程
│   ├── manifest.xml                 # Edge 540 目标设备，v2.3.0，eng & zhs
│   ├── monkey.jungle                # 严格类型检查 typecheck=2，中英双语资源隔离
│   ├── source/                      # View、LayoutMetrics、Power/W'/Grade/Lap 引擎与单元测试
│   ├── resources/                   # 英文配置项、字符串、图标与 5 套 Barlow Bold BMFont 字库
│   ├── resources-zhs/               # 简体中文配置项字符串
│   ├── tools/                       # Swift BMFont 光学字距生成脚本与开源 Barlow-Bold.ttf (OFL)
│   └── bin/
│       ├── VeloGlance.prg           # v2.3.0 Release 侧载成品（37 KB）
│       └── VeloGlance-v2.3.0.iq     # v2.3.0 Connect IQ 商店发布包（34 KB）
├── prototype/                       # 早期离线交互式 246x322 像素设计工作台
├── design-demos/                    # 早期视觉方向探索（A / B / C）
└── docs/                            # 设计规范、像素预算与代码审查记录
```

---

## 本地编译与单元测试 / Build & Test

环境要求：**Connect IQ SDK 9.3.0+**（含 `edge540` 设备包）、**OpenJDK 21**、Garmin 开发者签名私钥（`.der`）。

```bash
# （可选）重新烘焙 5 套光学字距 Barlow Bold BMFont 字库（macOS Swift）
swift connectiq/tools/gen_bmfonts.swift

# 编译 Edge 540 Release 侧载包
monkeyc -r -d edge540 \
  -f connectiq/monkey.jungle \
  -o connectiq/bin/VeloGlance.prg \
  -y /path/to/developer_key.der \
  -w

# 导出 Connect IQ Store .iq 发布包
monkeyc -e -r \
  -f connectiq/monkey.jungle \
  -o connectiq/bin/VeloGlance-v2.3.0.iq \
  -y /path/to/developer_key.der \
  -w

# 在 Edge 540 模拟器中运行全部 8 项单元测试
monkeyc -t -d edge540 \
  -f connectiq/monkey.jungle \
  -o connectiq/bin/VeloGlance-test.prg \
  -y /path/to/developer_key.der
monkeydo connectiq/bin/VeloGlance-test.prg edge540 -t
```
