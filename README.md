# QUOTA-UNCHAINED · 免费算力解放协议

> 把 DeepSeek Harness（DSH）从付费额度里解放出来，挂到 CodeBuddy 官方 CLI 的登录态上，直接调用混元 Hy4 / GLM / Kimi / DeepSeek 等模型——零额外 API Key、零中转、零订阅。

**平台**：Windows 11 / DSH Desktop profile
**状态**：已实测跑通，本仓库当前会话即由 `codebuddy-cli/hy4flash-free` 生成。

---

## 一、为什么需要这套方案

目标是让 Agent 跑在免费额度上，而不是消耗 DeepSeek 官方余额。逐条实测结论：

| 路线 | 实测结果 | 根因 |
|---|---|---|
| WorkBuddy 直连（`dsh-connect-workbuddy`） | HTTP 400 `code 11128` / `channel_reject` | 网关按**消息开头白名单**识别官方客户端。DSH 注入的系统提示词无论以 `<\|im_start\|>system:` 还是 `<project_instructions>` 开头，都不在白名单内。固定指纹每轮字节相同，重试只会重复拿到 400。 |
| our-free-model（opencode 免费池） | `Free usage limit reached` | 12 个 `*-free` 模型共用同一个 opencode 免费配额，换模型无意义。 |
| Trae / 豆包（`dsh-trae-connect`） | `no usable credential` / `code 2001` | 插件要求 `.trae-auth.json` 里的 `ideToken/appId/clientId`，而 Trae 不把这些值写进磁盘，需要一次性抓包；促销模型还额外校验 new-user promo identity。 |
| Qoder | `PAT 无效或已过期（exchange 400）` | 凭证过期。 |
| **CodeBuddy 官方 CLI** | **跑通** | 官方客户端身份，网关渠道校验天然放行；复用本机已登录账号的额度。 |

**结论**：唯一同时满足「免费 + 官方身份 + 免抓包」的入口是 CodeBuddy CLI。

---

## 二、工作原理

```
DSH 会话
  └─ provider: codebuddy-cli  (dsh-codebuddy-cli 插件)
       └─ 读取 CodeBuddy CLI 登录态
            └─ %LOCALAPPDATA%\CodeBuddyExtension\Data\Public\auth\*.info
                 └─ codebuddy -p --model <id>  →  官方网关  →  你的免费额度
```

CLI 登录一次后，插件自动跟随其凭据刷新；插件自己的令牌副本写在 `$DSH_HOME/.codebuddy-cli-auth.json`，**从不回写** CLI 的认证文件。

---

## 三、一键安装

前置：Windows + Node.js 22+ + 已安装 DSH Desktop profile。

```powershell
# 1. 安装官方 CodeBuddy CLI
npm install -g @tencent-ai/codebuddy-code

# 2. 登录（会给出 Web 登录页，扫码完成）
codebuddy --serve --port 8899 --auth none
#   浏览器打开 http://127.0.0.1:8899/  → 国内站点登录  → 扫码
#   完成后 Ctrl+C 停掉这个临时服务

# 3. 验证登录态
codebuddy -p "reply with exactly: AUTH_OK" --model hy4flash-free
#   期望输出: AUTH_OK

# 4. 运行本仓库的安装脚本（幂等，自动备份）
powershell -ExecutionPolicy Bypass -File .\scripts\install-free-quota.ps1
```

脚本做的事：

1. 安装 `dsh-codebuddy-cli` 到暂存目录，用 Junction 挂进 `~/.dsh/profiles/desktop/node_modules/`
2. 在 profile 的 `package.json` 里加依赖和 bundle（已有则跳过）
3. 把那些持续报错的 provider 用 `disabled: true` 从模型选择器里摘掉（可随时恢复）
4. 把默认模型设成 `codebuddy-cli / hy4flash-free`
5. 每一步都留 `.bak-<时间戳>` 备份

**改完必须完全退出 DSH 再启动。**

---

## 四、可用的免费模型

登录账号后由上游下发，实测清单：

```
hy4flash-free       ← 默认，Hy4 旗舰 flash，96 万上下文，免费档
hy4std              hy4flash           deepseek-v4.1-flash
deepseek-v4-pro     glm-5.4            glm-5.3
glm-5.3-flash       glm-5.2            space-bunny
step-5              minimax-m4         minimax-m3.1-flash
kimi-k3.1-pro       kimi-k3-1          kimi-k2.8-preview
mimo-v2.6-pro
```

在 DSH 模型选择器里切到 **CodeBuddy** 分组即可。

---

## 五、验证

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\verify.ps1
```

检查项：CLI 是否存在、登录态是否有效、插件是否接入、profile 配置是否指向免费模型、被禁用的 provider 列表。

---

## 六、Agent 之间收发消息这件事

原问题里的「WorkBuddy 和 Trae 收不到消息」与额度问题是两件独立的事。

Agent HUD 官方文档明确写了：**Windows 上 Cursor / TRAE / WorkBuddy / ZCode / Qoder / Qoder CN / QoderWork / Kimi Code 暂不能收发消息**；HUD 在这些客户端上不安装回调，既无法把消息送进它们的会话，也认不出是哪条会话在发。这是上游平台限制，改本机配置解决不了。

| 客户端 | Windows 端收发消息 |
|---|---|
| DeepSeek Harness | 支持（HUD 插件 + 会话内队列） |
| Claude Code / Codex / Pi / OpenCode | 支持 |
| WorkBuddy / TRAE / Qoder / Kimi Code | 上游暂未开放回调 |

免费额度问题已经解决；HUD 消息这条仍在等上游支持。如果只需要在 DSH 会话之间传话，用 HUD 的 DSH 插件即可正常工作。

---

## 七、回滚

每个被修改的文件旁边都有 `.bak-<时间戳>`。覆盖回去，重启 DSH，即恢复原状。

```powershell
# 例：恢复 profile 配置
Copy-Item "$env:USERPROFILE\.dsh\profiles\desktop\cordis.patch.yml.bak-20261211-224831" `
          "$env:USERPROFILE\.dsh\profiles\desktop\cordis.patch.yml" -Force
```

---

## 八、许可与边界

MIT。仅驱动用户**本人**的 CodeBuddy 账号在本机调用，不分发任何凭据、token 或账号数据。与腾讯、CodeBuddy、DeepSeek 无隶属关系。

致谢：`dsh-codebuddy-cli`（fu827707013）、`dsh-workbuddy-connect`、`workbuddy2api`。
