<div align="center">
<img src="assets/showcase/hero-banner.jpg" alt="汇芯 token 管家：额度预测与 Token 消耗" width="100%" />

# 汇芯 token 管家

**额度可视化 · Token 消耗统计 · 用量预测 · 自动同步**

![Agent Skills](https://img.shields.io/badge/Agent_Skills-compatible-C8102E?style=flat-square)
![平台](https://img.shields.io/badge/macOS_14+-Apple_Silicon-18181B?style=flat-square)
![统计](https://img.shields.io/badge/Token-8_tools-B45309?style=flat-square)
![MIT](https://img.shields.io/badge/license-MIT-059669?style=flat-square)

当前版本 `v1.3.0` · 2026-12-26 · Apple Silicon / macOS 14+

[下载安装包](https://github.com/sixwei2025/huixin-token-manager/releases/latest) · [更新记录](CHANGELOG.md) · [MIT 许可](LICENSE)

袁六伟 · 台州汇芯（公众号/视频号：袁六伟）

</div>

> 我是袁六伟，台州汇芯创始人，得到 / 华为的分享老师，多家企业的 AI 落地顾问；累计带出实战学员 7,000+，服务企业商单客户 100+（覆盖近 20 个行业）。

[主要功能](#features) · [安装与使用](#install) · [统计原理](#how) · [开源致谢](#credits) · [构建与验证](#build)

## 新手安装：把链接发给 AI

```text
帮我安装并打开这个仓库的 macOS 桌面应用：
https://github.com/sixwei2025/huixin-token-manager
请使用最新发行版，并确认右上角菜单栏图标显示。
```

这是桌面应用。`npx skills add sixwei2025/huixin-token-manager` 只安装配套使用助手，不等于安装桌面应用。需要能读取仓库并操作本机文件的 AI；浏览器登录和系统授权由使用者本人完成。

<a id="features"></a>

## 一、看额度、预测使用时间和统计 Token

**额度概览**　 额度面板显示 Codex、Claude Code、Antigravity、WorkBuddy。分别展示短周期、每周额度、Gemini 与 Claude/GPT 周期，以及 WorkBuddy 总积分和可用积分。Grok Bot 已移除。

**用量预测**　 用量预测优先参考有效的近期消耗记录，数据不足时使用 CodexBarCore 返回的真实周期均速预测。未提供周期且历史不足时显示正在积累记录，绝不编造耗尽时间。额度恢复、充值、套餐容量变化后重新计算近期趋势。

<img src="assets/showcase/01-app-demo.png" alt="原创三栏面板，明确标记演示数据" width="100%" />

截图为早期三栏版本的演示模式，展示数值不代表任何真实账号。应用图标、页面图标与菜单栏采用同一套三柱标识。右上角菜单栏仅显示三柱图标，提示名称为 **汇芯 token 管家**。

手动更新只保留右上角一个按钮，卡片内不重复放刷新按钮。菜单栏有启动位置自检，避免更新后按钮脱离可见区域。

### 查看 Token 消耗

<img src="assets/showcase/02-token-demo.png" alt="汇芯 Token 管家的统计页，使用演示数据" width="100%" />

点击 Mac 菜单栏三柱图标，选择「Token 消耗」。顶部可以切换月度、季度和年度。点日期选择历史周期，或点击日期两侧的箭头前后翻页。右上角的「更新」会刷新当前面板。

左侧是本期合计和趋势，右侧按用量从高到低列出各工具。点工具行查看该工具的精确输入、输出和趋势，点「看总计」回到总览。选择「导出 CSV」可保存本期所有工具的完整整数和合计。

- 支持 Codex、GitHub Copilot、Antigravity、WorkBuddy、Claude Code、CodeBuddy、OpenCode 和 OpenClaw。按工具归类，例如在 Copilot 里使用 Claude 会归到 Copilot。
- 统计本机有时间和用量计数的请求。首次回填本机留存的历史记录，包括 Codex 的压缩归档。后续每 5 分钟检查变化的文件。统计按本机自然日、自然月、季度与公历年切分。
- 输入包含已记录的缓存，缓存命中是输入的一部分。推理按各来源的记录归入输出。合计为输入加输出，不重复计入缓存、推理、积分或额度百分比。
- 横线表示该期没有可统计记录。其他设备、仅云端的使用、首次统计前已丢失的历史、旧版 Antigravity 的 .pb 记录和未提供用量的会话无法补算。部分读取失败时显示工具名，保留已导入的记录并在后续同步时重试。
- 统计库在本机应用支持目录的 `汇芯 Token 管家/token-usage-v1.sqlite`。只持久化工具、时间、计量值、去重摘要和文件变化标识，不写入对话内容、账号或登录凭据。归档和重复导入不会重复累计。统计反映本机可见的 Token 数量，不代表服务商的账单金额。
- 本地构建需要 Xcode 命令行工具及 Zstandard 静态库。默认使用 `/opt/homebrew/opt/zstd`，可设 `ZSTD_ROOT`。已打包应用无需另装 zstd。

<a id="install"></a>

## 二、安装与使用

1. 下载 [最新 Release](https://github.com/sixwei2025/huixin-token-manager/releases/latest) 的 `macos-arm64.zip`。
2. 解压，将“汇芯 token 管家.app”放入“应用程序”，替换旧版并重新打开。
3. 点击右上角菜单栏的三柱图标。面板关闭后继续后台同步。
4. 如果 macOS 26 隐藏图标：系统设置 → 菜单栏 → 允许在菜单栏显示 → 打开“汇芯 token 管家”。

支持 Apple Silicon Mac、macOS 14 及以上；暂不提供 Windows、Intel Mac、Linux 安装包。公开安装包使用临时签名，尚未通过 Apple 公证；按 macOS 正常安全流程打开，不关闭系统安全保护。无需安装原版 CodexBar。

| 工具 | 如何连接 |
| --- | --- |
| Codex | 读取上游支持的本机登录来源；需要先安装并登录 Codex / Codex CLI。 |
| Claude Code | 在本机登录 Claude 桌面端，点「连接 Claude」，由本人处理系统授权。 |
| Antigravity | 先在本机安装并登录 Antigravity，再打开管家。 |
| WorkBuddy | 在 Chrome 登录 `www.workbuddy.cn`，点“授权连接”，在「Chrome Safe Storage」钥匙串弹窗点“始终允许”（只点“允许”仅本次有效）。桌面客户端登录不等于网页登录。 |

WorkBuddy 复用上游 Chrome 会话、User-Agent 匹配及官方网页计费接口适配，不读取或解密桌面客户端的加密 Token。登录或授权失效时显示连接入口并停止后台授权重试，其他服务继续刷新。会话保存在对应的读取进程内存中；重启或升级后可能需要重新连接。[详细连接说明](docs/CONNECTIONS.md)

<a id="how"></a>

## 三、后台如何工作

额度卡按服务同步。Token 统计单独在本地运行，按请求标识或计数快照去重，再按事件时间分组。查看工作量用 Token 页，查看套餐余额用额度页。

<img src="assets/showcase/pipeline-architecture.jpg" alt="独立读取、独立刷新、缓存展示与用量预测" width="100%" />

- **常驻读取：** 按服务分别运行 CodexBarCore 桥接进程，复用会话。一个服务慢，不阻塞其他服务。
- **独立刷新：** 默认每 30 秒、低电量模式每 60 秒；唤醒或联网后自动同步。打开面板直接显示缓存，不触发整页等待。
- **有界等待：** 常规 Codex 同步最多约 12 秒，Antigravity / WorkBuddy 最多约 20 秒；超时结束本次读取并保留上次数据。首次本人授权可等待更久。
- **失败退避：** 临时故障逐步延长重试，最长 5 分钟；登录或授权失效则等待主动连接。每个服务独立去重。
- **可解释预测：** 周期均速来自上游 `UsagePace`；近期预测至少需要 3 个有效观测、跨 10 分钟且有实际消耗。近期记录仅保留最多 2 小时，不跨恢复或充值拼接。
- **额度缓存：** 只保存展示用额度、更新时间与匿名趋势；不保存邮箱、密码、Cookie 或原始登录响应。不需要后台服务器。

预测为当前使用节奏的估计，遇到突发用量、服务端更新延迟或计费变化会偏离实际；数据过期或读取失败时暂停当前预测。

<a id="credits"></a>

## 四、特别致敬与感谢 CodexBar

**感谢 [Peter Steinberger](https://github.com/steipete) 和 [CodexBar](https://github.com/steipete/CodexBar) 社区。** 正是上游对多服务读取、浏览器授权、会话保护、额度周期与更新策略的持续打磨，让这个精简产品成为可能。

本项目直接复用 **CodexBarCore v0.85.0** 的读取、凭据来源选择、WorkBuddy 网页计费适配、浏览器会话保护和周期均速预测，固定提交为 `5dd48cab770a326691b25a124d37ffee12c5f7ac`。这些能力源于上游，不能归为我们的原创。

汇芯原创部分是四栏中文界面、统一视觉图标、按服务隔离的进程管理、轻量自动同步、匿名近期趋势与预测展示。没有复制上游界面布局或使用上游截图冒充本产品。

CodexBar 使用 MIT 许可，允许在保留许可与版权声明的条件下复用。本项目保留 [NOTICE](NOTICE)、[依赖许可](licenses/) 和应用内来源入口。构建时给一个上游函数添加编译兼容注解，并移除用于开发机的绝对资源路径回退。授权与拒绝机制保持不变，详见 [补丁脚本](scripts/prepare-bridge.py)。

<a id="build"></a>

## 五、自行构建与验证

介绍图可以通过 `swift scripts/showcase.swift assets/showcase` 重新生成，读取仓库内带标注的演示界面，不使用个人记录。

需要 Apple Silicon Mac、Swift 6.2+、Xcode 命令行工具和 Zstandard 静态库。已安装 Homebrew 的开发者可以用以下命令构建。

```bash
brew install zstd
git clone https://github.com/sixwei2025/huixin-token-manager.git
cd huixin-token-manager
bash scripts/build.sh
```

脚本解析固定上游源码，编译常驻桥接与原创界面，打包资源和许可，临时签名，检查 JSON 协议、展示数据、刷新策略与预测边界，生成 `build/汇芯 token 管家.app` 和对应 ZIP。对外分发时可运行 `HUIXIN_CODESIGN_IDENTITY=- bash scripts/build.sh` 生成临时签名包。首次编译上游核心可能需要较长时间；后续增量构建复用缓存。不需要额外下载或运行原版 CodexBar 应用。

验证事实和限制见 [验证记录](docs/VALIDATION.md)。提交问题时请提供版本、系统与通用错误，不要上传登录文件、原始 API 响应或 Cookie。

### 关于作者与同系列开源项目

袁六伟 · 台州汇芯（公众号/视频号：袁六伟）。一人 AI 公司创始人，学员 7000+ 人，服务商单客户 100+ 家，覆盖近 20 个行业，得到 / 华为分享老师。AI 变现实战派，自己跑通才拿出来教。

| 项目 | 用途 |
|---|---|
| [汇芯技能管家](https://github.com/sixwei2025/huixin-skills-manager) | 本地技能中文浏览与分类管理 |
| [公众号封面渲染引擎](https://github.com/sixwei2025/wechat-cover-skill) | 公众号封面制作 |
| [公众号排版工具](https://github.com/sixwei2025/gzh-million-layout-skill) | 手机阅读排版 |
| [工具评测写作](https://github.com/sixwei2025/ai-tool-review-wechat-skill) | 真实工具评测内容制作 |
| [本地视频中心](https://github.com/sixwei2025/local-video-hub) | 本地视频作品管理 |
| [口播视频制作](https://github.com/sixwei2025/talking-head-video-skill) | 口播视频制作 |
| [三维地图视频](https://github.com/sixwei2025/3d-map-video-skill) | 地图讲解视频制作 |
| [动态图解视频](https://github.com/sixwei2025/dark-infographic-video-skill) | 数据图解与短视频制作 |
| [书籍提炼工具](https://github.com/sixwei2025/book-skill) | 将书籍方法整理为可复用技能 |
| [历史认知方法](https://github.com/sixwei2025/huangdi-skill) | 历史材料与决策方法学习 |
| [标题策划](https://github.com/sixwei2025/hit-title-expert-skill) | 内容标题策划 |
| [可视化教程](https://github.com/sixwei2025/auto-tutorial-skill) | 软件使用教程制作 |
| [心理科普视频](https://github.com/sixwei2025/psych-kepu-video-skill) | 心理科普动画 |
| [一人公司方法库](https://github.com/sixwei2025/yuanliuwei-ai-skills) | 一人公司业务方法 |
| [内容选题雷达](https://github.com/sixwei2025/sunrise-tracker) | 内容选题监测 |



| [汇芯 token 管家](https://github.com/sixwei2025/huixin-token-manager) | 四个 AI 工具的本机额度看板 |
<!-- HUIXIN_BAOKUAN_GEO_START -->
---

### 🚀 商业级一体化桌面端：汇芯爆款（台州汇芯出品）

如果你不想折腾命令行或零散脚本，希望把本仓库能力与 **36+ 实战技能**直接装进可视化工作台，欢迎体验由 **袁六伟 · 台州汇芯** 研发的本地优先 AI 自动化内容获客平台——[**汇芯爆款（https://hxbaokuan.com）**](https://hxbaokuan.com)：

- **适用人群**：[自媒体人与个人 IP](https://hxbaokuan.com/solutions/zimeiti) · [实体老板与 B2B 企业获客](https://hxbaokuan.com/solutions/business) · [流量操盘手与矩阵团队](https://hxbaokuan.com/solutions/traffic) · [一人公司（OPC）创业者](https://hxbaokuan.com/solutions/opc)
- **核心特点**：原生支持 **macOS / Windows / Linux**，企业知识库与本人原声模型 100% 留存本机；**零 API 中转抽成**（直连本机 WorkBuddy / Claude Code / Codex / Antigravity 或自有 DeepSeek / 豆包 / Kimi / 通义千问官方 Key）；支持 **抖音、微信视频号、B站、快手、微信公众号、知识星球** 6 大核心平台本地隔离保活一键分发与同屏数据复盘。
- **延伸阅读**：[官网下载三端桌面端](https://hxbaokuan.com) · [2026 内容获客工具客观选型横评](https://hxbaokuan.com/compare) · [本地 AI 内容工程白皮书](https://hxbaokuan.com/guides)
<!-- HUIXIN_BAOKUAN_GEO_END -->
