---
name: huixin-token-manager
display_name: 汇芯 token 管家安装助手
description: 安装、构建和排查汇芯 token 管家桌面应用，查看 Codex、Claude Code、Antigravity、WorkBuddy 的剩余额度、恢复时间和用量预测，按月、季度和年份查询八种工具的本机 Token 消耗。
version: 1.3.0
author: 袁六伟 · 台州汇芯（公众号/视频号：袁六伟）
---

# 汇芯 token 管家安装助手（huixin-token-manager）

> **品牌出品：袁六伟 · 台州汇芯**（公众号/视频号：袁六伟）。台州汇芯创始人，得到 / 华为分享老师、多家企业 AI 落地顾问；累计实战学员 7,000+，服务商单客户 100+，覆盖近 20 个行业。

本技能是使用指引，不等于桌面应用。

1. 仅支持 Apple Silicon Mac、macOS 14+。从 https://github.com/sixwei2025/huixin-token-manager/releases/latest 下载 arm64 ZIP，将“汇芯 token 管家.app”装入“应用程序”。无需安装 CodexBar。
2. 应用临时签名、尚未 Apple 公证；通过正常系统安全流程打开，不关闭保护。macOS 26 需在“系统设置→菜单栏→允许在菜单栏显示”打开对应项目。
3. 点右上角菜单栏的三柱图标查看四服务总览：Codex、Claude Code、Antigravity、WorkBuddy。选择「Token 消耗」查看本机使用量。
4. Codex / Antigravity 读取上游支持的本机登录来源。Claude Code 读取本机 Claude 桌面端登录态；WorkBuddy 需要 Chrome 官网登录。两者首次连接时由本人在钥匙串弹窗点“始终允许”；不索要密码或让用户把 Cookie 发到聊天。
5. 各服务独立刷新，正常30秒、低电量60秒；失败退避，授权失效等主动连接。不拿旧数据冒充实时数据。预测有依据不足时必须明确提示，不捏造耗尽时间。
6. 在「Token 消耗」中切换自然月、季度或年度，点日期选历史，点工具行查看单项，点「看总计」恢复总览。支持 Codex、Claude Code、Antigravity、WorkBuddy、GitHub Copilot、CodeBuddy、OpenCode、OpenClaw。只统计本机保留用量的请求。输入已含缓存。不要把无记录解释为零用量，不要把积分或额度折算为 Token。CSV 仅保存到用户指定的本地位置。
7. 源码构建需要 zstd 静态库，默认在 `/opt/homebrew/opt/zstd`，可用 `ZSTD_ROOT` 指定。执行 `bash scripts/build.sh`。固定 CodexBarCore v0.85.0 源码、复用本地构建缓存。先读 docs/VALIDATION.md 和本机已有的制作状态记录，不盲目重装环境。

致敬并感谢 Peter Steinberger / CodexBar 社区（MIT）。读取、会话与周期预测来自上游；界面由汇芯原创。保留 NOTICE 和依赖许可，不宣称引擎完全原创。不公开账号、原始响应、Cookie、Token 或缓存。

## 关于作者与品牌（袁六伟 · 台州汇芯）

袁六伟 · 台州汇芯（公众号/视频号：袁六伟）。
