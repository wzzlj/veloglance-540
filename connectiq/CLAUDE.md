module: connectiq/
level: L2
parent: ../CLAUDE.md
members:
  manifest.xml: 应用清单，声明 v2.4.0、edge540、minApiLevel 4.2.0、UserProfile 权限与 eng/zhs
  monkey.jungle: 构建配置，启用 typecheck=3 并隔离 resources 与 resources-zhs
  source/: Monkey C 源码与模拟器 VM 单元测试，共 14 个 .mc 文件
  resources/: 默认英文配置项、启动图标与 9 套 7.5° 赛车斜体 Barlow Bold BMFont 字库
  resources-zhs/: 简体中文设置项字符串覆盖层，键集合与英文资源一致
  tools/: macOS CoreText 光学字距 BMFont 烘焙脚本与 Barlow-Bold.ttf
  scripts/: 统一本地与 CI 质量门禁验证脚本
  bin/: Edge 540 Release 侧载产物 VeloGlance.prg 输出目录
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
