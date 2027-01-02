# 逃出地下工厂_改版_0.05

以 [Nerou2 官方 0.05fix](https://github.com/Nerou2/mahou-shoujo-escape-godot/tree/58d7159772) 为基线的非官方改版。保留自宅、星衣典藏、硬核模式、社区模组、自动存档、整份进度及多存档。源码的 config/version 保持 0.05fix，交付名为 0.05。仓库只收录增量脚本、补丁、构建工具、自测与文档。

- [导入 0.04 老存档](docs/0.05_老存档导入.md) 说明个人档、预设档和编号槽位的导入、覆盖、备份与折算规则。
- [0.05 移植记录](docs/0.05_移植记录.md) 列出 29 份官方脚本改动、3 份新增脚本及验证方式。
- [补丁应用](patches/README.md) 说明如何在官方 LF 副本重建脚本。
- [0.04 原功能清单](docs/0.04_完整改动说明.md) 与同期文档保留作历史参考。

## 使用

PC 版从 0.05 起支持按安装目录独立存档。EXE 旁的 `Saves/` 已有可写的 0.05 存档时优先使用该目录。若没有此目录或用户数据目录已有存档，游戏也可能继续使用 `user://`。要隔离官方版和改版，请分目录安装并确认实际存档位置。升级前备份存档，跨目录迁移可用存档管理器导出和导入。

标题页「菜单 → 存档管理」支持旧版养成 ZIP。转换报告会展示等级、货币、物品、技能折算。导出 0.05 读档时，ZIP 的 `manifest.json` 会另外附带可选的 `profile_extras`（当前外观选择 `wardrobe` 与技能栏顺序 `bar`，每项带 size/sha256）；导入后这些设置写入该档案新生成的开局读档，官方 0.05 忽略该键、照常只用 4 个 cfg。选择独立档案或确认覆盖后，再从「读档」进入自宅。标题顶部可打开存档列表。局内进度、结算、天赋和技能顺序跟随所属存档。

局内按 F8 或从暂停菜单打开控制台。修改器作用于真实角色。持续项点亮后生效，再点一次关闭。拘束耐久再次点击当前档即恢复原值。快感清零和拉满只在关闭控制台时执行最后一次选择，切换页签不会触发。再按同一按钮可取消待执行的快感修改。拘束工坊支持真实、纯外观两层，含马具口衔、马具开口器、马具口栓及电击项圈。工坊顶部可选择「头颈与躯干」「下身与足部」等分类。「解除当前层」只解除当前分类页的拘束，和「全部脱下」一样保留腿环。胸部行是 3 档皮革胸带加一个「胸绳（随上身绳缚）」选项：胸绳的等级与颜色跟随已穿的上身绳缚，换上不同等级的上身绳缚时胸绳同步。电击项圈和 K9 依各自的社区开关显示。穿戴前请确认当前层，尤其是解除、全脱和套用预设时。

手机默认对调布局，PC 默认原版。可从标题页或暂停菜单的「设置 → 画面 → 界面布局」切换。展开新版右栏显示技能，收起后回到底部。「天赋与法术 → 技能栏顺序」与局内均可拖动。魔法熟练度达到 5 时开放八格背包，腿环另有两格。出发携带数量遵循官方规则。

## 自测与构建

使用 Python 3.12、Git、Godot 4.7.2 控制台、GDRE Tools、带 Zstandard 的 Node.js 24 和 JDK 17。把仓库放在工作目录内作为一个子目录。其同级放置 `upstream_0.05fix_src/`、`official_pc_0.05fix/逃出地下工厂.exe`、`official_downloads/MahouEscape-0.05fix-Android.apk` 和本地验收样本 `accept_fixtures/`。工具根目录在工作目录的上一级，具体相对位置见 `build.py` 及 `src/make_selftest.py`。请用 UTF-8 模式，在本仓库根目录执行。

```powershell
python -X utf8 -B src/make_selftest.py
python -X utf8 -B src/make_selftest.py random_map scene_terms departure_terms_005 exit_circle_005 archive_005
python -X utf8 -B src/make_selftest.py field_layout_005 interface_scale_005 inventory_drag_005
python -X utf8 -B build.py compile pc android
python -X utf8 -B build.py sign verify
python -X utf8 -B src/rebuild_patches.py
```

自测先复制官方项目并执行首次 import。Windows 证书库不可读时，可在 Python 环境提供 certifi，测试副本会单独引用该证书包。真实存档、负例样本和证书均不随仓库提供。编译目标为 GDRE 的 4.5.0-stable 字节码。签名由持有原密钥的维护者在本机执行，进程环境变量为 `MAHOU_KEYSTORE_PASS`。不要把凭据放进代码或日志。验证会对比官方与改版 PCK、两份 APK、签名、包信息及反编译抽样。

构建中间文件写入同级 `staging/`，成品和日志写入 `out_accept/`。PC 文件名为 `逃出地下工厂_改版_0.05.exe`。Android 文件名为 `逃出地下工厂_改版_0.05.apk`，桌面名「地下工厂改版」，包名 `org.mahou.escape.modpack`，versionCode 21，versionName 0.05。与官方包可共存，与旧改版共用签名和包名。更新前请自行保留存档副本。

## 致谢与来源

- **Nerou2** 与上游贡献者：游戏本体与 0.05fix 源码（GPL-3.0-only）。
- **月光工坊（[@Annywer](https://github.com/Annywer)）· Moonlight ModForge**：仓库 [Annywer/mahou-shoujo-escape-godot · 分支 `feature/moonlight-modforge`](https://github.com/Annywer/mahou-shoujo-escape-godot/tree/feature/moonlight-modforge)，上游 PR [#3](https://github.com/Nerou2/mahou-shoujo-escape-godot/pull/3)，许可 GPL-3.0-only。控制台 F8 双页面板的 **UI 风格与部分素材**借用/参考自月光工坊的 ModForge 面板；**本改版不是基于月光工坊的工程修改而来**（工程基线是官方 0.05fix 源码及历次改版增量）。详见 [`NOTICE.md`](NOTICE.md)。
- **巧琳（[@qiaolin523](https://github.com/qiaolin523)）· gfactory_online04**：感谢巧琳的《联机0.4 三合一工具箱》提供功能参考。修改器页及配套逻辑已根据官方 0.05fix 接口独立重写，未引入该模块代码。原模块无明确再分发许可。**拘束工坊页只借用了 UI 布局/交互框架**，其目录、内容、可用性判断与状态机均为我们重做。详见 [`NOTICE.md`](NOTICE.md)。
- 社区模组作者：**@xinghuozhong**（K9 收押模组，[K9-MOD](https://github.com/xinghuozhong/K9-MOD)）、**@JunnyHUI**（Windows 便携存档、地图标记、屏幕水痕）。
- 独立复核与部分修复由 OpenAI Codex（GPT）协助完成；第三方工具与许可（Godot Engine、GDRE Tools 等）归各自作者。

本仓库由 **chsq-OvO** 维护；非官方改版，与 Nerou2、月光工坊、巧琳及上述作者均无隶属关系。使用与分发时请遵守 GPL-3.0-only 以及上游的素材声明；[`NOTICE.md`](NOTICE.md) 有完整来源清单。
