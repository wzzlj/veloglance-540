# VeloGlance 540 `v1.0`

专为 **Garmin Edge 540**（`246 × 322 px` MIP 反射屏）打造的瑞士排印风格 Connect IQ 全屏数据字段（Complex DataField）。以**高对比度、低认知负担、一瞥即读**为核心，覆盖功率区间、W′ 无氧余额、配速差值、坡度趋势与单圈统计。

> A Garmin **Edge 540** (`246 × 322 px`) Connect IQ Complex DataField built around Swiss editorial typography and single-glance high-contrast readability on MIP reflective displays.

---

## 界面模拟预览 / Preview (`v1.0`)

| 白天模式（Day Mode） | 夜间模式 + W′ 低余额告警（Night Mode & W4 Alert） |
| :---: | :---: |
| ![VeloGlance v1.0 Day Mode](docs/assets/preview-day.svg) | ![VeloGlance v1.0 Night Mode](docs/assets/preview-night.svg) |

---

## 核心特性 / Features

- **顶部状态栏 + 刘海时钟**：左侧总骑行时间（`H:MM:SS`）、居中黑色刘海时钟（`HH:MM`，自动跟随 12/24 小时制）、右侧单圈时间（`M:SS` / `H:MM:SS`）。
- **D3 配速平衡条**：全宽 `228 px` 单色配速差值条，实时对比当前速度与全程均速（范围 `±5.0 km/h`，`±0.5 km/h` 中性死区，骑行满 60 秒后激活）。
- **坡度 × 速度双区**：
  - 左侧：低对比度背景坡度斜线（适配 MIP 反射屏）叠加始终带符号的实时坡度（`+4.2%` / `-12%`），内置距离抽稀与气压跳变过滤。
  - 右侧：`44 px` 实时速度 + 堆叠小写 `km /h`，下方居中显示 `LP`（单圈均速）与 `AVG`（全程均速）。
- **P2 功率区间条 + 功率主视觉**：
  - 7 段 Z1–Z7 彩色功率区间条，当前区间高亮拉高，下方黑色三角实时指示 NP 所在区间。
  - `66 px` 主功率数字（支持 3s / 1s 切换）按当前功率区间动态着色，右侧 `3s / W` 固定锚点不跳动。
  - 下方居中一行显示 `NP / LP / W'`：内置标准微分 **W′bal 无氧余额模型**（默认 `CP=245W / W'=20000J`），余额 `≤ 20%` 自动触发 **W4 红底白字告警**（恢复至 `≥ 25%` 解除）。
- **心率 × 踏频动态图标区**：固定锚点对称排布，左侧心跳脉动红心 + `32 px` 心率，右侧随踩踏旋转的曲柄图标 + `32 px` 踏频（停脚自动回正）。
- **底部里程栏**：居中一行显示 `总里程 / ▲总爬升 / 单圈里程`（矢量三角形保证国行 APAC 与国际版固件一致清晰）。
- **自适应主题与分屏回退**：自动跟随码表白天/夜间背光模式，在非全屏分屏槽位（高度 `< 260 px`）自动切换紧凑视图。

---

## 安装到 Edge 540 / Sideloading

1. 下载或获取已编译成品 [`connectiq/bin/VeloGlance.prg`](connectiq/bin/VeloGlance.prg)。
2. 通过 USB 将 Edge 540 连接电脑（macOS 可使用 OpenMTP），把 `VeloGlance.prg` 复制到码表的 `Garmin/Apps/` 目录。
3. 断开连接，在码表骑行活动配置中新建 **1 栏全屏数据页**，选择 **Connect IQ → VeloGlance** 即可使用。

---

## 目录结构 / Repository Structure

```text
veloglance-540/
├── connectiq/                 # Garmin Connect IQ Monkey C 工程
│   ├── manifest.xml           # Edge 540 目标设备，支持 eng & zhs
│   ├── monkey.jungle          # 严格类型检查 typecheck=2，中英双语资源
│   ├── source/                # View、LayoutMetrics、Power/W'/Grade/Lap 引擎与单元测试
│   ├── resources/             # 英文配置项、字符串与图标
│   ├── resources-zhs/         # 简体中文配置项字符串
│   └── bin/VeloGlance.prg     # v1.0 编译成品（可直接侧载）
├── prototype/                 # 离线交互式 246x322 像素设计工作台
├── design-demos/              # 早期视觉方向探索（A / B / C）
└── docs/                      # 设计规范、像素预算、模拟图资源与代码审查记录
```

---

## 本地编译与单元测试 / Build & Test

环境要求：**Connect IQ SDK 9.3.0+**（含 `edge540` 设备包）、**OpenJDK 21**、Garmin 开发者签名私钥（`.der`）。

```bash
# 编译 Edge 540 正式包
monkeyc -d edge540 \
  -f connectiq/monkey.jungle \
  -o connectiq/bin/VeloGlance.prg \
  -y /path/to/developer_key.der \
  -w

# 在 Edge 540 模拟器中运行全部 6 项单元测试
monkeyc -t -d edge540 \
  -f connectiq/monkey.jungle \
  -o connectiq/bin/VeloGlance-test.prg \
  -y /path/to/developer_key.der
monkeydo connectiq/bin/VeloGlance-test.prg edge540 -t
```
