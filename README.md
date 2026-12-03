# VeloGlance 540 `v2.0.1`

专为 **Garmin Edge 540**（`246 × 322 px` MIP 反射屏）打造的瑞士排印风格 Connect IQ 全屏数据字段（Complex DataField）。以**高对比度、低认知负担、一瞥即读**为核心，覆盖功率区间、W′ 无氧余额、红绿配速差值、ClimbPro 风格坡度楔形、心率区间内嵌图标与单圈统计。

> A Garmin **Edge 540** (`246 × 322 px`) Connect IQ Complex DataField built around Swiss editorial typography and single-glance high-contrast readability on MIP reflective displays.

---

## 界面模拟预览 / Preview (`v2.0`)

<p align="center">
  <img src="docs/assets/preview-simulator.png" alt="VeloGlance v2.0 Edge 540 Simulator Preview" width="340" />
</p>

---

## 核心特性 / Features

- **无刘海简洁顶栏**：左侧当前时间（`HH:MM`，自动跟随 12/24 小时制），右侧右对齐显示 `圈时间 / 骑行时间`（如 `4:04 / 0:07:30`），国行/国际版均预留安全上沿留白与防碰撞保护。
- **D3 红绿配速平衡条**：全宽 `228 px` 双向差值条（量程 `±10.0 km/h`，`±0.5 km/h` 中性死区，有效采样满 60 秒激活），0 轴右侧（快于均速）绿显、左侧（慢于均速）红显。
- **ClimbPro 风格坡度楔形 × 速度双区**：
  - 左侧：上方 `23 px` 坡度数字 + `12 px` 浅灰 `%` 单位，下方实心斜坡楔形随陡度自适应拉伸并按 7 级语义着色（下坡冷蓝、平路灰、`1~3%` 浅绿、`3~6%` 绿、`6~9%` 橙、`9~12%` 红、`≥12%` 深紫红），内置距离抽稀、Auto Pause 断窗与气压跳变过滤。
  - 右侧：`44 px` 实时速度 + 基线对齐堆叠小写 `km /h`，下方居中显示 `LP`（单圈均速）与 `AVG`（全程均速）。
- **P2 功率区间条 + 功率主视觉**：
  - 7 段 Z1–Z7 彩色功率区间条，当前区间高亮拉高；`66 px` 主功率数字（支持 3s / 1s 切换）按当前区间动态着色，右侧 `3s / W` 固定锚点不跳动。
  - 下方居中一行显示 `NP / LP / W'`：内置标准微分 **W′bal 无氧余额模型**（默认开启、`CP` 自动跟随 `FTP`、`W' = 20000 J`，余额 `≤ 20%` 触发 **W4 红底白字告警**；设置关闭 `W'` 时自动隐藏该槽位并居中剩余两项）。
- **心率区间内嵌红心 × 旋转曲柄图标区**：
  - 左侧放大红心（`24 × 22 px`）内部直接显示纯白粗体实时心率区间（`1`–`5`），读取佳明活动心率区间并内置防异常档案单调校验；
  - 右侧同步放大的自行车曲柄图标随踩踏旋转（停脚自动回正）。
- **底部双栏里程与爬升**：左侧 `圈距离 / 骑行距离`（如 `1.0km / 10.8km`），右侧 `▲ 圈爬升 / 总爬升`（如 `▲60m / 307m`），内置三级极值自动收紧机制，百公里+千米爬升永不碰撞。
- **自适应主题、分屏回退与中英双语设置**：自动跟随日夜模式，非全屏/窄栏自动切换紧凑视图，中英文设置资源完全隔离。

---

## v2.0 主要更新 / What's New in v2.0

- 顶部状态栏去除黑色刘海，重构为 `当前时间 | 圈时间 / 骑行时间` 并增加国行顶部物理留白。
- D3 速度平衡条升级为左红右绿语义色，满格量程调整为 `±10.0 km/h`。
- 坡度模块升级为 **ClimbPro 风格实心坡面楔形 + 拆层 `%` 单位**，完全消除图形遮挡文字。
- 去掉 P2 功率条下方 NP 三角；放大心率/踏频图标并在红心内部嵌入 `1–5` 实时心率区间。
- 底部栏新增单圈爬升追踪，重构为 `圈距离/骑行距离 | ▲圈爬升/总爬升` 并加入三级防碰撞保护。
- 修复 Codex 审查出的全部 P1/P2 问题（中英文资源隔离、1 Hz 时间分桶 NP、改 FTP 立即刷区间、Auto Pause 断窗、Garmin `0xFF` 损坏心率区间防护、国行位图纵向预算保护等），Release 编译包缩减至 **25 KB**。

---

## 安装到 Edge 540 / Sideloading

1. 从 [Releases](https://github.com/wzzlj/veloglance-540/releases) 或 [`connectiq/bin/VeloGlance.prg`](connectiq/bin/VeloGlance.prg) 下载 Release 版 `VeloGlance.prg`（25 KB）。
2. 通过 USB 将 Edge 540 连接电脑（macOS 可使用 OpenMTP），把 `VeloGlance.prg` 复制到码表的 `Garmin/Apps/` 目录。
3. 断开连接，在码表骑行活动配置中新建 **1 栏全屏数据页**，选择 **Connect IQ → VeloGlance** 即可使用。

---

## 目录结构 / Repository Structure

```text
veloglance-540/
├── connectiq/                       # Garmin Connect IQ Monkey C 工程
│   ├── manifest.xml                 # Edge 540 目标设备，v2.0.0，eng & zhs
│   ├── monkey.jungle                # 严格类型检查 typecheck=2，中英双语资源隔离
│   ├── source/                      # View、LayoutMetrics、Power/W'/Grade/Lap 引擎与单元测试
│   ├── resources/                   # 英文配置项、字符串与图标
│   ├── resources-zhs/               # 简体中文配置项字符串
│   └── bin/
│       ├── VeloGlance.prg           # v2.0.1 Release 侧载成品（25 KB）
│       └── VeloGlance-v2.0.1.iq     # v2.0.1 Connect IQ 商店发布包（24 KB）
├── prototype/                       # 离线交互式 246x322 像素设计工作台
├── design-demos/                    # 早期视觉方向探索（A / B / C）
└── docs/                            # 设计规范、像素预算、模拟图资源与代码审查记录
```

---

## 本地编译与单元测试 / Build & Test

环境要求：**Connect IQ SDK 9.3.0+**（含 `edge540` 设备包）、**OpenJDK 21**、Garmin 开发者签名私钥（`.der`）。

```bash
# 编译 Edge 540 Release 侧载包
monkeyc -r -d edge540 \
  -f connectiq/monkey.jungle \
  -o connectiq/bin/VeloGlance.prg \
  -y /path/to/developer_key.der \
  -w

# 导出 Connect IQ Store .iq 发布包
monkeyc -e -r \
  -f connectiq/monkey.jungle \
  -o connectiq/bin/VeloGlance-v2.0.iq \
  -y /path/to/developer_key.der \
  -w

# 在 Edge 540 模拟器中运行全部 7 项单元测试
monkeyc -t -d edge540 \
  -f connectiq/monkey.jungle \
  -o connectiq/bin/VeloGlance-test.prg \
  -y /path/to/developer_key.der
monkeydo connectiq/bin/VeloGlance-test.prg edge540 -t
```
