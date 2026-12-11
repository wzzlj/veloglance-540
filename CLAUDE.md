project: VeloGlance 540 - Garmin Edge 540 (246x322 MIP) Connect IQ 全屏骑行数据字段 (v2.4.0)
stack: Garmin Connect IQ SDK 9.3.0+ (minApiLevel 4.2.0) + Monkey C (typecheck=3) + OpenJDK 21 + Swift CoreText BMFont + Bash/Python 3.12 CI
directory:
  connectiq/: Monkey C 工程、双语资源、BMFont 工具与质量门禁（6 个子目录：source/、resources/、resources-zhs/、tools/、scripts/、bin/）
  .github/workflows/: GitHub Actions 静态质量门禁流水线
config:
  connectiq/manifest.xml: 应用元数据、edge540 设备目标、v2.4.0 版本、UserProfile 权限与 eng/zhs 语言声明
  connectiq/monkey.jungle: 启用 typecheck=3 严格类型检查，映射源码与中英双语资源路径
  .gitignore: 排除签名私钥、编译中间产物与版本化 .iq 商店包
  .github/workflows/static-checks.yml: 在 push 与 PR 时运行 connectiq/scripts/verify.sh --static-only
