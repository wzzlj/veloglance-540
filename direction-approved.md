# Direction Approved — VeloGlance Edge 540

- **日期**：2026-11-28
- **展示的三套方向初稿**（严格 246 × 322 px，并排对比板 `design-demos/index.html`）：
  1. 方向 A · 精密赛道仪器（`design-demos/dir-a-precision.html`）
  2. 方向 B · 极速阅读粗黑体（`design-demos/dir-b-telemetry.html`）
  3. 方向 C · 瑞士排印与呼吸留白（`design-demos/dir-c-editorial.html`）
- **用户选择原话**：`做 C`
- **锁定的方向 C 视觉基因**：
  - 大字腔 700 清晰无衬线数字（`tabular-nums`，防强光粘连）
  - D3 速度偏差条：纯单色 `4 px` 细锐条 + 末端 `2 × 10 px` 垂直刻度帽，中性区 `< 0.5 km/h` 仅显示中心零锚点
  - P2 七段功率区间灯：`228 px` 精确对称（`7×30 + 6×3`，左右边距 `9 px`），常规 `5 px` / 激活 `15 px` 干脆方角矩形 + 下方 `NP` 三角指针
  - 功率主数字视觉居中 + 右置基线对齐 `W`，`W` 上方保留紧凑 `3s` 标识（已按用户微调确认开启），保留充足垂直留白
  - 心率 × 踏频：**HC1** 纯排印数字 + 克制大写 `BPM` / `RPM`
  - W′bal：**W3 去条 + W4** 方正红底白字块（`2 px` 微圆角，20% 触发 / 25% 解除迟滞）
