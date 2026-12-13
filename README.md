# LifeLog（朝夕册）· 个人生活管理 App

自用的个人生活管理 App：**财务管理 + 健康记录 + 外语学习 + AI 助手**。

**数据全部存在手机本地**，除 AI 对话与识图外，所有功能完全离线可用。

> 当前版本：**v0.7.0**（`pubspec.yaml`：`0.7.0+7`）
> 产品与技术方案见 [docs/技术方案.md](docs/技术方案.md)；
> 当前完成度、已知限制与交接说明见 [docs/项目进度.md](docs/项目进度.md)。
> **版本节奏**：每月一个 `x.x`，每季度一个 `x.0`，其余修复走 `x.x.x`；同一条 `x.x` 线只保留最新安装包（发新版时下架旧包，源码 tag 保留）。

## 功能

| 模块 | 能力 |
|---|---|
| 财务管理 | 分类记账、转账、**资产 / 投资 / 负债三类账户**与净资产、投资市值与盈亏、月度预算、**周 / 月 / 年账单**（横滑周期条）、**金额计算器**、**资产历史统计**、**分类历史常用**、收支趋势、**收支排行 / 分类占比（一键切换）**、流水筛选、**支付截图识图记账** |
| 健康管理 | 体重 / 体脂、**六项围度一次录入**（综合 2×3 视图 + 雷达图 / 六线对比）、运动记录（**小时 + 分钟**）、周 / 月 / 年趋势对比、BMI |
| 外语学习 | **学习时长计时与周 / 月 / 年统计**；**英语学习子模块**：CET-4 / CET-6 / 考研英语 / IT 行业必备词汇四本词库（共 13,775 词）、SRS 背词、**看释义拼写 / 听音拼写测验**、词库批量导入、TTS 发音、英语学习统计 |
| AI 助手 | 「小朝」多轮对话、流式输出、Markdown 渲染、**按住说话（松手直接发送）**、**41 个 Function Calling 工具**覆盖记账 / 账户 / 预算 / 健康 / 词库 / 回收站 / 主题设置（含查改删流水与投资市值）、识图草稿、长按复制对话 |
| 外观 | 6 种主题色（晨绿 / 海蓝 / 靛紫 / 暖橙 / 玫红 / 青碧），即时生效并持久化，跟随系统深色模式 |
| 安全与备份 | PIN / 指纹解锁、启动免 PIN、AES-256-GCM 加密备份包导出导入 |
| 数据管理 | **数据空间**（真实数据与测试数据各自独立、随时切换）、**回收站**（恢复 / 彻底删除 / 清空，词库级联）、**CSV 导出**（流水 / 体重 / 围度 / 运动 / 学习 / 测验） |

## 下载安装

### Android

安装包通过 [GitHub Releases](https://github.com/Jules-jl-l/lifelog/releases) 发布，不放进源码仓库（避免仓库体积随版本膨胀）。
文件名规则为 `lifelog-v<版本>.apk`，按需下载：

| 版本 | 安装包 | 大小 | 说明 |
|---|---|---|---|
| **v0.7.0** | [lifelog-v0.7.0.apk](https://github.com/Jules-jl-l/lifelog/releases/download/v0.7.0/lifelog-v0.7.0.apk) | 约 70 MB | 当前版本，通用包（arm64-v8a / armeabi-v7a / x86_64） |
| **v0.6.1** | [lifelog-v0.6.1.apk](https://github.com/Jules-jl-l/lifelog/releases/download/v0.6.1/lifelog-v0.6.1.apk) | 约 70 MB | 历史版本（0.6 线保留版本），通用包（arm64-v8a / armeabi-v7a / x86_64） |
| **v0.5.0** | [lifelog-v0.5.0.apk](https://github.com/Jules-jl-l/lifelog/releases/download/v0.5.0/lifelog-v0.5.0.apk) | 约 70 MB | 历史版本，通用包（arm64-v8a / armeabi-v7a / x86_64） |
| **v0.3.1** | [lifelog-v0.3.1.apk](https://github.com/Jules-jl-l/lifelog/releases/download/v0.3.1/lifelog-v0.3.1.apk) | 约 67 MB | 历史版本，通用包（arm64-v8a / armeabi-v7a / x86_64） |

- 历史版本同样在 [Releases](https://github.com/Jules-jl-l/lifelog/releases) 页面下载。
- **同一条 `x.x` 线只保留最新安装包**：0.6 线现保留 v0.6.1；v0.6.0 已下架，v0.6.2 的功能已全部包含在 v0.7.0 中（仅版本号不同），为免重复也一并下架。
- **v0.3.0 的安装包因语音识别缺陷已下架**，请使用 v0.7.0。
- **v0.1.0、v0.4.0、v0.4.1 的 Release 已下架**（v0.1.0 当时未上传 APK，v0.4.0 标题乱码，v0.4.1 未发布）；对应源码仍在 Git 历史与 tag 中。
- 支持 **Android 7.0（API 24）及以上**；包含三种 ABI，真机与模拟器都能装。
- 下载后用文件管理器打开安装；首次安装需允许「安装未知来源应用」。
- 安装包使用 **debug 签名**，开源自用，直接安装即可。
- 升级时直接覆盖安装即可，本地数据会保留（数据库版本会自动迁移）。

### iOS

iOS **不提供预编译安装包**。受 Apple 签名机制限制，`.app` / `.ipa` 无法像 APK 一样直接发给普通用户安装，而且必须在 macOS + Xcode 上构建并签名。

因此项目对 iOS 只提供 **源码与构建文档**，需要自行编译安装：

- 构建步骤见下文 [iOS](#ios)。
- 用免费 Apple ID 即可安装到自己的设备（7 天有效，到期重新签名即可）。
- 需要 iOS 版的人自行编译安装。
- 当前 iOS 端**尚未经过真机验证**，暂不建议直接在日常主力机上使用。

## 技术栈

- **框架**：Flutter 3.47（Dart 3.13），Android + iOS（iOS 工程已配置，**尚未经过 iOS 真机验证**）
- **本地存储**：Drift（SQLite），无服务端、无账号体系
- **状态管理**：Riverpod 3（导航使用原生 Navigator）
- **图表**：fl_chart；**Markdown**：flutter_markdown_plus；**语音**：speech_to_text
- **AI**：任意 OpenAI 兼容接口直连，App 内可配置 **Base URL / API Key / 模型名**（默认 DeepSeek：`deepseek-chat` 文本 + `deepseek-flash` 识图）
- **隐私**：PIN / 指纹（local_auth）+ 加密备份包（AES-256-GCM + PBKDF2）

## 目录结构

```
LifeLog/
├─ README.md
├─ LICENSE
├─ .gitignore
├─ docs/
│  ├─ 技术方案.md          # 产品与技术方案
│  └─ 项目进度.md          # 完成度、兼容性结果、已知限制与交接
├─ scripts/
│  └─ scan_secrets.py      # 提交前密钥扫描（pre-commit）
├─ app/                    # Flutter 工程
│  ├─ lib/
│  │  ├─ main.dart / app.dart
│  │  ├─ core/             # 主题、周期、金额/时间、加密
│  │  ├─ data/             # Drift、仓库、统计、AI、备份
│  │  ├─ features/         # finance / health / study / ai / lock / settings / home
│  │  └─ shared/           # 图表、统计卡、周期横滑条
│  ├─ assets/branding/
│  ├─ assets/wordlists/     # CET-4 / CET-6 / 考研 / IT 四本词库 JSON
│  ├─ android/
│  └─ ios/                  # iOS 工程（Bundle ID com.lifelog.lifelog，iOS 15.0）
├─ testcases/              # 本地维护的用例与自动化（已忽略，不入库）
└─ .verify/                # 本地测试截图（已忽略，不入库）
```

## 开发环境

| 组件 | 版本要求 | 本机现状 |
|---|---|---|
| Flutter SDK | 3.x stable | 3.47.7（`D:\apps\flutter`） |
| JDK | 17（不要用 8） | `D:\apps\Java\jdk-17` |
| Android SDK | 含 `cmdline-tools` + platform + build-tools | SDK 37.0.0 |

当前状态：`flutter analyze` 无告警，354 个自动化测试通过（测试代码在本地 `testcases/`，不随仓库发布）。

### 国内网络下的两个必要适配

若 `github.com` 与 `maven.google.com` 不可达，构建会直接失败。仓库已内置以下适配：

1. **Gradle 镜像**：`android/settings.gradle.kts` 与 `android/build.gradle.kts` 优先使用
   `https://dl.google.com/dl/android/maven2`（Google 官方 CDN），绕开被墙的 `maven.google.com`。
2. **sqlite3 预编译库镜像**：`pubspec.yaml` 的 `hooks.user_defines.sqlite3.url_pattern`
   把下载地址指向 GitHub 加速镜像。**若你的网络能直连 GitHub，删掉这段 `hooks` 即可。**
   注意不要用 `dependency_overrides` 把 `sqlite3` 降到 2.x —— drift 依赖 3.x 的 API，会编译失败。

另：本机用 `curl` 下载大文件若报 `CRYPT_E_REVOCATION_OFFLINE`，加 `--ssl-no-revoke`。

## 快速开始

```bash
cd app
flutter pub get
flutter run
```

本机 `flutter` 不在 PATH 时，可用 dart snapshot（`cwd` 必须是 `app/`）：

```powershell
$dart = "D:\apps\flutter\bin\cache\dart-sdk\bin\dart.exe"
$snap = "D:\apps\flutter\bin\cache\flutter_tools.snapshot"

& $dart $snap pub get
& $dart $snap analyze
& $dart $snap build apk --release --target-platform android-x64
```

首次运行后，进入「我的 → AI 服务配置」填写 **Base URL、API Key 与模型名**
（Key 只存本机 Android Keystore / iOS Keychain，不写入代码、不进入仓库）。未配置时 AI 降级为本地规则记账。

| 服务 | Base URL | 模型示例 |
|---|---|---|
| DeepSeek（默认） | `https://api.deepseek.com` | `deepseek-chat` / 识图 `deepseek-flash` |
| OpenAI | `https://api.openai.com/v1` | `gpt-4o-mini` / 识图 `gpt-4o` |
| 硅基流动 | `https://api.siliconflow.cn/v1` | `Qwen/Qwen2.5-72B-Instruct` |
| 通义千问（兼容模式） | `https://dashscope.aliyuncs.com/compatible-mode/v1` | `qwen-plus` |
| 本地 Ollama | `http://<电脑IP>:11434/v1` | `qwen2.5` |

- Base URL 填到版本路径即可，客户端会自动补 `/chat/completions`
- 识图模型可留空：DeepSeek 回落到 `deepseek-flash`，其他服务复用对话模型

### 打包说明

- 模拟器（x86_64）：`flutter build apk --release --target-platform android-x64`
- 真机（ARM）：去掉 `--target-platform`，或显式 `android-arm64`
- 当前 release 包使用 debug 签名（`CN=Android Debug`），直接安装使用即可
- minSdk 24 / targetSdk 36；已确认 arm64-v8a、armeabi-v7a、x86_64 三套 ABI 与 16KB 页对齐

### iOS

> ⚠️ **iOS 工程已完成配置，但尚未经过 iOS 真机验证。** 本仓库**不提供 iOS 安装包**（`.ipa` / `.app`），只提供源码与构建文档，需要自行在 macOS 上编译并签名。以下内容为代码与工程层面的适配，
> 需要在 macOS + Xcode 中构建并在 iPhone / iPad 上逐项验证后才能认为 iOS 端可用。

- 工程：`app/ios`，Bundle ID `com.lifelog.lifelog`，部署目标 **iOS 15.0**
- 显示名「朝夕册」；已配置 `NSFaceIDUsageDescription`、`NSMicrophoneUsageDescription`、
  `NSSpeechRecognitionUsageDescription`、`NSPhotoLibraryUsageDescription`
- AppIcon 已替换为品牌图标；iPad 分享面板已补 `sharePositionOrigin` 锚点
- 锁屏在 iOS 上显示「面容 ID 解锁」；TTS 使用 `playback` 音频会话（静音开关下也能发音）
- 深色模式锁屏 / 启动页已显式设置状态栏图标颜色
- 卸载重装时按安装标记清理 Keychain 残留 PIN / API Key（老版本升级会保留原凭据）
- 需要在 **macOS + Xcode** 上构建（Windows 无法编译 iOS）：

```bash
cd app
flutter pub get
cd ios && pod install && cd ..
open ios/Runner.xcworkspace   # 在 Xcode 选择自己的 Apple ID Team 后运行到设备
```

> 首次在 Mac 构建时请验证：Face ID / Touch ID 解锁、按住说话权限与语音输入、
> 相册识图、备份与 CSV 分享到「文件」App、TTS 发音、卸载重装后的引导流程，
> 以及真机上的 SQLite 数据目录读写。

## 测试

测试用例、自动化脚本与截图属于本地验证资产，已通过 `.gitignore` 排除：

- `testcases/test-cases.md`：267 条用例
- `testcases/test-report.md`：执行报告、兼容性矩阵、缺陷清单
- `testcases/automation/`：34 个测试文件 / 322 个测试

运行方式（`cwd=app/`）：

```powershell
Get-Process dart, flutter_tester -ErrorAction SilentlyContinue | Stop-Process -Force
& $dart $snap test ..\testcases\automation --reporter compact
```

改数据表后重新生成 Drift 代码：

```powershell
& $dart run build_runner build --delete-conflicting-outputs
```

## 数据与隐私

- 数据只存在手机本地 SQLite，不经过任何自建服务端，也不上传第三方
- 支持 PIN / 指纹解锁；后台超过 5 分钟回前台需重新解锁
- 支持**导出 / 导入加密备份包**（自设密码），换机时用它迁移
- PIN 与 API Key 不在备份包内（存 Android Keystore / iOS Keychain），换机后需重新设置

> ⚠️ **数据只有一份，请定期导出备份。** 换机、丢机或误删且无备份时无法找回；
> 备份密码一旦遗忘，备份包也无法解开。

## 开源与保密

仓库中**不包含任何真实凭据与个人数据**：

- API Key 由使用者在 App 内自行填写，存 `flutter_secure_storage`（Android Keystore / iOS Keychain）
- 签名文件（`*.jks` / `*.keystore` / `key.properties`）、`.env`、本地数据库与备份包均已排除
- 测试用例与截图（`testcases/`、`.verify/`）仅在本地保留，不进入仓库
- 提交前由 `pre-commit` 钩子运行 `scripts/scan_secrets.py` 拦截疑似真实密钥：

  ```bash
  pip install pre-commit && pre-commit install
  ```

- 若密钥曾进入历史提交，请**立即到服务商后台轮换该 Key**，再用 `git filter-repo` 清理历史

## 历史变更

### v0.7.0（2026-12-14）

- 起始版本号调整：按「每月 x.x、每季度 x.0、其余 x.x.x」的节奏发布，本次把已完成的 AI 能力收进 v0.7.0
- AI 助手支持**任意 OpenAI 兼容接口**：App 内可配置 Base URL、API Key、对话模型与识图模型（DeepSeek / OpenAI / 硅基流动 / 通义千问 / 本地 Ollama 等）
- AI 助手工具从 17 个扩到 **41 个，覆盖 App 全部功能**：流水明细查询 / 修改 / 删除、账户改名校验、投资市值更新、分类增改删、预算删除、净资产历史、健康记录查改删、单词与词库管理、学习计时、回收站恢复、主题色与助手改名
- AI 页交互打磨：去掉常驻「复制」行（改长按菜单）、跨天日期分隔、回到底部、点空白收键盘、空输入发送置灰、未配置提示紧凑化、会话抽屉改版与删除二次确认
- 移除首页底部「当前数据空间」提示条
- 版本号 `0.7.0+7`，354 个自动化测试通过

### v0.6.2（2026-12-13）

- AI 助手从「只能用于 DeepSeek」改为**任意 OpenAI 兼容接口**：App 内可配置 Base URL、API Key、对话模型与识图模型
- 新增「AI 服务配置」弹窗（替换原「DeepSeek API Key」）：支持 OpenAI、硅基流动、通义千问、本地 Ollama / vLLM 等；Base URL 会自动补 `/chat/completions`
- 报错提示带上当前服务域名，并区分 401/403、402、404（模型名或地址错误）与超时 / 连不上
- 移除首页底部「当前数据空间」提示条，数据空间入口统一放在「我的 → 数据空间」
- 版本号 `0.6.2+6`，345 个自动化测试通过

### v0.6.1（2026-11-29）

- 趋势图点选改为**常驻竖线指示**：不再弹出遮挡曲线的黑色数值浮层，具体数值在图表下方展示；财务、体重、围度、资产历史、学习时长等全部趋势图统一
- 财务首页的「分类占比」不再单独占一张卡，并入「收支排行」卡片；点标题右侧图标可在排行与饼图之间切换
- 饼图重做：圆心显示总额，下方两列图例标明每个分类与占比，点击图例可**切换高亮**对应扇区（扇区外扩、其余变淡，再点取消）；小占比扇区不再堆叠百分比
- 版本号 `0.6.1+5`，336 个自动化测试通过

### v0.6.0（2026-11-09）

- 新增**数据空间**：每个空间一份独立的 SQLite 数据，财务 / 健康 / 学习 / AI 全部随之切换；适合把真实数据与测试数据分开保存
- 数据空间支持新建空白、**复制当前数据**、切换、重命名、删除；空间清单独立落盘，重启后保留
- 侧栏底部常驻「当前数据空间」提示条（非默认空间时显示），点击直达空间管理，避免把测试数据当成真实数据
- 记一笔不再选择具体时间，只精确到日期
- 趋势图触摸提示改为常驻：松手后数值气泡仍保留，直到切换页面或周期
- 财务收支趋势新增**平均值虚线**（周 / 月为日均、年为月均，随收入 / 支出方向切换）与对应图例
- 版本号 `0.6.0+4`，336 个自动化测试通过

### v0.5.0（2026-11-09）

- 全模块大数值显示优化：图表 Y 轴按所有刻度实测宽度预留空间；金额卡片、排行榜、账户列表与流水金额在空间不足时自动缩小，不再被裁切
- 资产管家的历史趋势只展示有收支记录的月份 / 年份，没有记录的周期不占位
- 所有趋势图支持点选：点击某天或某月即显示该周期的具体数值（围度图为当天各部位数值）
- 流水明细改为**按日分组**：组头显示「11月9日 · 星期一」与当日累计支出 / 收入，日期之间带分割线；列表不再显示具体时分，改为显示备注与账户
- 流水明细新增筛选弹层：可按账户、商户、备注与日期区间组合筛选，可一键清除
- 接入 `flutter_localizations` 并固定简体中文：日期 / 时间选择器、长按菜单等系统控件不再出现英文月份与按钮
- 版本号 `0.5.0+3`，329 个自动化测试通过

### v0.4.1（2026-11-02）

- 修复资产历史图表 Y 轴刻度不均匀、顶部/底部刻度额外叠加导致的左侧显示问题
- Y 轴按当前字体倍率测量宽度并预留间距，大额金额自动使用「万」缩写，避免被裁切
- 没有数据记录的周期不再显示在 X 轴（资产历史、学习时长趋势）
- 版本号 `0.4.1+2`，322 个自动化测试通过

### v0.4.0（2026-11-02）

- 财务金额输入改为**计算键盘**：0-9、小数点、四则运算、删除与清空，支持直接运算；记一笔、账户余额 / 市值、预算均可使用
- 资产管家新增**历史统计**：按周 / 月 / 年回溯净资产变动，展示周期末与上期末的差值
- 记一笔选择分类后，商户 / 备注下方显示该分类**历史常用前 8 项**，点击填入
- 健康围度改为**六项一次录入**（胸 / 腰 / 臀 / 臂 / 大腿 / 小腿），颈围下线；运动时长改为**小时 + 分钟**输入
- 学习模块重构：主页面为**学习时长统计**，支持开始 / 结束自动计时；原英语学习作为「英语学习」子模块
- 修复财务平均值口径：周 / 月按已过天数、年按已过月数计算日均 / 月均
- 数据库升级到 **schema v6**（新增 `study_sessions`）；322 个自动化测试通过

### v0.3.1（2026-10-23）

- 修复真机语音**只识别第一句**、或松手提示「没听清」：改为单次识别会话，并在松手后等待最终识别结果再发送
- 长按语音增加震动反馈：开始拾音中震、进出取消区轻震、松手取消重震
- **下架 v0.3.0 安装包**：该版本语音存在缺陷，请使用 v0.3.1

### v0.3.0（2026-10-23）

- 完成 iOS 工程适配（权限文案、品牌图标、Podfile、面容 ID、TTS 音频会话、状态栏、Keychain 重装清理），**尚未经过 iOS 真机验证**
- AI 助手支持删除账户，用户消息也可复制
- 语音改为松手直接发送

### v0.2.0（2026-10-22）

- 四本内置词库（13,775 词）、拼写 / 听写测验、回收站、CSV 导出
- 围度综合视图（雷达图 / 六线对比）
- 资产 / 投资 / 负债三类账户与净资产口径

### v0.1.0（2026-10-20）

- 首个开源版本：财务、健康、学习、AI 助手、主题色、PIN / 生物识别、加密备份

## 版本与路线

| 版本 | 状态 | 范围 |
|---|---|---|
| **v0.1.0** | 历史版本 | 工程骨架 + 财务 + 健康 + 学习 + AI 助手（流式 / Markdown / 语音 / 16 工具 / 识图 / 离线队列）+ 主题色 + PIN / 指纹 + 加密备份；兼容性验证完成 |
| **v0.2.0** | 历史版本 | 四本内置词库（13,775 词）、拼写 / 听写测验、回收站、CSV 导出、AI 豆包式对话与按住说话、围度综合视图（雷达图 / 六线对比）、资产 / 投资 / 负债三类账户与净资产口径；schema v5 |
| **v0.3.0** | 历史版本 | iOS 工程适配（**未经 iOS 真机验证**）、AI 删除账户与用户消息复制、语音松手直发；**安装包已因语音缺陷下架** |
| **v0.3.1** | 历史版本 | 修复语音只识别第一句 / 松手「没听清」；长按语音震动反馈（开始中震、取消区轻震、取消重震）；291 个自动化测试通过 |
| **v0.4.0** | 历史版本 | 财务计算键盘、资产历史统计、分类历史常用、六项围度一次录入与颈围下线、运动时长小时+分钟、学习时长计时与英语学习子模块、平均值口径修复；schema v6；322 个自动化测试通过 |
| **v0.4.1** | 历史版本 | 修复资产历史图表 Y 轴刻度不均匀 / 被裁切，大额金额使用「万」缩写；无数据周期不再显示在 X 轴；322 个自动化测试通过 |
| **v0.5.0** | 历史版本 | 大数值完整显示、资产历史只显示有记录周期、全部趋势图可点选、流水按日分组统计与账户/商户/备注/日期筛选、系统控件中文化；329 个自动化测试通过 |
| **v0.6.1** | 历史版本 | 趋势图点选改为常驻竖线、分类占比并入收支排行并可切换、饼图图例点击高亮；336 个自动化测试通过 |
| **v0.6.2** | 历史版本 | AI 服务可配置（Base URL / API Key / 对话模型 / 识图模型，支持任意 OpenAI 兼容接口）、移除底部数据空间提示条；345 个自动化测试通过 |
| **v0.7.0** | 当前版本 | AI 服务可配置 + **41 个 Function Calling 工具覆盖全功能** + AI 页交互打磨 + 移除数据空间提示条；354 个自动化测试通过 |
| **v0.6.0** | 历史版本 | 数据空间（真实 / 测试数据独立、复制、切换、重命名、删除）、记一笔精确到日、收支趋势平均值虚线；336 个自动化测试通过 |
| **iOS 真机验证** | 待进行 | `app/ios` 工程、权限文案、品牌图标、Podfile（iOS 15.0）已就绪；需 macOS + Xcode 构建并在 iPhone / iPad 上验证 |
| 后续 | 计划 | iOS 真机验证、ARM64 真机包验证 |

> 版本号以 `app/pubspec.yaml` 的 `version` 为准，当前为 `0.7.0+7`（显示版本 v0.7.0，构建号 7）。

**发布规则**

- **节奏**：每个自然月发布一个 `x.x`；每季度发布一个 `x.0`；其余修复 / 小改动走 `x.x.x`。
- **构建号**：每次发版 `+N` 递增（`0.7.0+7` → 下一版 `0.7.1+8`），用于覆盖安装与版本排序。
- **Release 保留**：同一条 `x.x` 线只保留最新一个安装包，发新版时下架该线旧包；不同 `x.x` 线各保留最后一版。源码 tag 一律保留，不随 Release 删除。若某个版本的功能已完全包含在更新的版本里（只是版本号不同），则合并为只留新版。

## 许可证

[MIT](./LICENSE)
