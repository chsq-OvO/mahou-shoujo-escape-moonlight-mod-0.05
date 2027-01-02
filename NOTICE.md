# 来源与第三方声明（NOTICE）

本仓库是《魔法少女又白给了 · 逃出地下工厂》的非官方社区改版，基于上游 **0.05fix** 源码（tag `0.05fix`，commit `58d7159772`，2027-01-01 更新版）。本改版由 **chsq-OvO** 维护，与 Nerou2 及下列原作者均无隶属关系。

## 1. 上游游戏与素材

- **Nerou2 / mahou-shoujo-escape-godot** — https://github.com/Nerou2/mahou-shoujo-escape-godot （Copyright (c) 2026 Nerou2 及贡献者）。
- 上游**自有程序源代码、测试与构建脚本**采用 **GPL-3.0-only**；本仓库的改版代码是对上游 0.05fix 对应文件的衍生/新增，同样按 **GPL-3.0-only** 发布。
- **游戏素材不在代码许可内**：立绘、头像、图标、场景、模型、动画、音乐、语音、音效、字体、台词、剧情等非代码内容（含代码文件中嵌入的台词/剧情）归各自权利人所有；上游 [ASSET_RIGHTS.md](https://github.com/Nerou2/mahou-shoujo-escape-godot/blob/0.05fix/ASSET_RIGHTS.md) 说明公开仓库与下载不另行授予这些素材的复制、修改、再分发或商用许可。
- 本仓库**不包含**任何游戏素材文件、截图或官方 exe/apk，也不包含任何第三方 keystore/口令。

## 2. 月光工坊 · ModForge（界面风格 / 部分素材参考）

- **作者**：月光工坊（GitHub：[@Annywer](https://github.com/Annywer)）
- **代码仓库**：https://github.com/Annywer/mahou-shoujo-escape-godot （分支 `feature/moonlight-modforge`；上游 `main` 为基底）
- **上游 PR**：[#3 — Add Moonlight ModForge 0.3.18 mod framework and 11 mods](https://github.com/Nerou2/mahou-shoujo-escape-godot/pull/3)
- **许可**：**GPL-3.0-only**（PR 说明、`modforge/NOTICE.md` 与仓库根 `LICENSE`）。其 NOTICE 节选：“本目录（`modforge/`）的代码是《魔法少女又白给了 · 逃出地下工厂》0.3.18 的独立 Mod 扩展与本地市场实现，作为上游项目的可选贡献提交。代码许可：GPL-3.0-only，与仓库根目录 LICENSE 一致。不包含游戏本体、立绘、音频、字体、模型等游戏素材；这些内容的权利归原作者及相应权利人。”
- 感谢 Annywer 的 Moonlight ModForge。F8 控制台双页面板的 UI 风格与部分素材参考自该项目，相关部分保留原作者署名与 GPL-3.0-only 许可。本改版以官方 0.05fix 源码和历次改版增量为基线。官方社区模组「月光工坊」保留原名。

## 3. 巧琳 · gfactory_online04（修改器功能参考；拘束工坊 UI 参考）

- **作者**：巧琳（GitHub：[@qiaolin523](https://github.com/qiaolin523)）
- **原模块**：《联机0.4 三合一工具箱（gfactory_online04）》（`main.gd`、`trainer.gd`、`workshop.gd`、`o04_util.gd`、`infinite.gd`；本地留档版本 1.1.6，作者巧琳）。本地留档来自 QQ 群「白给再一再二不再三」分享的月光工坊独立模块包（`mods.7z`，SHA-256 `75c472837b0693977f86036293d7709310ffc7c5c6afd576a34953b2f42ebe7f`），在 `参考与上游/月光工坊_独立模块/`。
- **我们用了什么**（按维护者说明的准确范围）：
  - **修改器页**感谢巧琳提供功能参考。当前版本的 trainer.gd 和 console_util.gd 已按功能规格与官方 0.05fix 接口独立重写，没有移植 gfactory_online04 的代码。
  - **拘束工坊页（第二个页签）只借用了 UI**：页签、单槽操作、搜索、预设、批量等**界面布局与交互框架**参考自她的模块；工坊的目录、内容、可用性判断、状态机与固定目录均为**我们重做**（见 `cosmetic_restraints.gd` 头部注释：“交互结构参考巧琳的 gfactory_online04……但工坊的完整目录、可用性判断、状态机与固定目录仍用我们自己的实现”），不是从她的模块移植。
- **许可说明**：原模块的 mod.json 未声明 license，没有明确再分发许可。本地留档 README 提醒公开再分发前需取得作者许可。本仓库的 GPL-3.0-only 许可不涵盖该参考模块。
- **公开仓库情况**：巧琳的 GitHub 账号为 [qiaolin523](https://github.com/qiaolin523)，其 fork 为 https://github.com/qiaolin523/mahou-shoujo-escape-godot （目前公开分支中未见独立的 gfactory_online04 仓库；本地留档来自 QQ 群分享包）。

## 4. 其他致谢与第三方

- **K9 收押模组**：作者 [@xinghuozhong](https://github.com/xinghuozhong)（上游社区模组；其仓库：[xinghuozhong/K9-MOD](https://github.com/xinghuozhong/K9-MOD)）。上游仓库中已包含其 `mods/k9/`。本改版的 `new_mod/mods/k9/distribution.gd` 是上游 0.05fix 同名文件的修改版（加入纯外观盾整批预检与工坊适配）。
- **@JunnyHUI**：Windows 便携存档、地图标记、屏幕水痕（上游社区模组，见上游 `factory/title_screen.gd` 致谢列表）。
- **OpenAI Codex（GPT）**：对本改版做过独立只读复核，并直接修改过 5 条复核问题 + 腿环白名单（见 `docs/0.04移植独立复核-Codex-20261227.md`、`docs/0.04修复验收记录-20261227.md`）。它是协助工具，不是本仓库的版权人。
- **工具**（不随本仓库分发）：Godot Engine（MIT）、GDRE Tools / gdsdecomp（作者 bruvzg，GPL 系）、Node.js、Python、JDK、Android build-tools 等；详见各自许可。
- **上游贡献者**：上游 0.05fix 源码里的所有第三方声明与版权/许可文件继续有效（上游 `licenses/`、`ASSET_RIGHTS.md`）。
- **chsq-OvO**：本改版（0.04 移植、手机 UI 版、拘束工坊整合、K9 接入工坊、构建与测试）的维护者。
