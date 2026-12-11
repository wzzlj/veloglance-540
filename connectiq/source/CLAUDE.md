module: source/
level: L2
parent: ../CLAUDE.md
members:
  VeloGlanceApp.mc: 应用入口，创建 VeloGlanceView，转发配置刷新并在 onStop 刷盘断点
  VeloGlanceView.mc: WatchUi.DataField 薄视图壳，桥接骑行回调、TelemetrySession 与 TelemetryBands
  TelemetrySession.mc: 遥测领域唯一编排层，持有四大引擎、心率区间、均速回退与 vg_ckpt_v1 持久化
  PowerEngine.mc: 功率引擎，计算 1s/3s/10s/30s 功率、30s 滚动均值、1 Hz 整秒桶 NP、Zwift 阈值 7 区间迟滞与 6 区时间累计
  WPrimeEngine.mc: 无氧储备引擎，运行微分 W'bal 消耗/恢复模型、暂停离线恢复与 W4 低储备迟滞
  LapEngine.mc: 单圈引擎，追踪圈时长/距离/爬升/均速与时间加权均功，首圈对齐原生指标
  GradeEngine.mc: 坡度引擎，使用 25m 距离抽稀滑动窗口估算坡度并过滤低速与气压跳变
  LayoutMetrics.mc: 视觉令牌与调色板真源，定义 246x322 无卡片几何、速度条、Day/Night 64 色 MIP 色盘与对比度函数
  RenderMetrics.mc: 字体、公/英制单位与度量缓存层，加载 9 套 7.5° 赛车斜体 BMFont、1 Hz 热同步系统设置与 0..322px 锚点
  VectorIcons.mc: 无状态矢量图元模块，复用预分配缓存绘制 2px 亮绿斜切速度条、心电心形、曲柄、底栏图标与坡度楔
  PowerDeckRenderer.mc: 无状态功率主区渲染模块，绘制 Zwift 6 区时间堆叠条（样式 A 双框/白框）、68px 斜体主功率/Z 徽章与副行
  TelemetryBands.mc: 无状态带级渲染模块，绘制 12h AM/PM 与佳明上标小时顶栏、E3 悬浮 36s 心率折线、公/英制五段带与分屏布局
  SpeedSanityTest.mc: 核心算法回归测试模块，包含 14 项引擎、Zwift 6 区时间累计、顶栏时钟/圈时拆分、纯 64 色不变量与单位换算单元测试
  SessionSanityTest.mc: 会话边界回归测试模块，包含 18 项计圈防飙速、Zwift 堆叠条、E3 心率环缓、持久化容错与边界测试
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
