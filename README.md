# 自我开发——拯救（Self-Development: Salvation）

[![check](https://github.com/e-fity/self-development-salvation/actions/workflows/check.yml/badge.svg)](https://github.com/e-fity/self-development-salvation/actions/workflows/check.yml)
[![release](https://github.com/e-fity/self-development-salvation/actions/workflows/release.yml/badge.svg)](https://github.com/e-fity/self-development-salvation/actions/workflows/release.yml)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

2D 横版动作竖切片，Godot 4.7 / GL Compatibility，灰盒 M1（v0.2）。
可玩流程：启动页（雨幕 / 按任意键进入）→ 标题页（登录／注册或访客进入，再选开始 / 继续 / 雨巷试炼）→ 关卡（4 只近战木桩 + 2 只远程「雨鸦」/ 2 个检查点自动存档 / Boss「夜巡」）→ 结算页（S/A/B 评价）→ 重开或回标题。

![关卡：HUD、两段能量、远程雨鸦与飞行中的弹丸（公开仓库为占位角色）](docs/assets/screenshot_gameplay.png)

敌人皮肤（近战「流浪者」/ 远程「雨鸦」/ Boss「夜巡」，全部由代码绘制，无图片素材）：

![敌人皮肤：流浪者、雨鸦与夜巡](docs/assets/screenshot_enemies.png)

结算页：

![结算页](docs/assets/screenshot_results.png)

## 目录结构

```
.
├─ game/                   # Godot 工程（用 Godot 打开这个目录）
│  ├─ project.godot
│  ├─ export_presets.cfg   # Windows 发布包的资源范围
│  ├─ autoload/            # Log / Accounts / Data / Fx / Notice / Save / Settings / Audio / Debug 全局单例
│  ├─ data/                # player.json / enemies.json / boss.json（战斗配置）
│  ├─ scenes/
│  │  ├─ player/           # player.tscn + player.gd + player_attack.gd + player_evade.gd + player_skill.gd + player_pose.gd + camera_shake.gd
│  │  ├─ enemies/          # enemy_dummy.* / enemy_ranged.* / enemy_projectile.* / boss.*
│  │  ├─ combat/           # rect_query.gd（木桩、远程怪与 Boss 共用的矩形/圆形判定）
│  │  ├─ levels/           # 原关卡与雨巷试炼场景
│  │  └─ ui/               # splash / title / hud / pause_menu / settings_panel / tutorial / debug_panel / results
│  ├─ art/player/          # 角色立绘（AI 生成；导出包仍排除，缺失时回落到占位）
│  ├─ audio/{bgm,sfx}/     # 占位 BGM / 20 个音效
│  ├─ tests/               # 无界面冒烟、真窗口自动验收与测试辅助脚本
│  └─ build/               # 本地导出产物（忽略）
├─ server/accounts/        # 本地账号服务及 HTTP 回归测试
├─ docs/
│  ├─ prd/                 # 需求文档 v0.2、v0.1 评审建议、v0.2 总结
│  ├─ assets/              # 文档/评审用截图与标注图
│  ├─ 架构与逻辑说明.md
│  ├─ 代码审查报告.md
│  ├─ 工程规范.md
│  ├─ 代码规约.md
│  ├─ 隐私政策.md
│  ├─ 服务条款.md
│  └─ 迭代计划.md
├─ tools/
│  ├─ check.py             # 门禁：静态检查 + 可选 Godot 冒烟
│  ├─ export_windows.ps1   # 本机导出
│  ├─ docs/                # PRD / 评审 DOCX 生成、编辑器截图标注
│  ├─ assets/              # 立绘抠图、占位音效生成
│  └─ archive/             # 已执行的一次性 codemod（仅留档，不再运行）
├─ _backup/                # 临时备份和验收截图（忽略）
├─ .github/actions/        # setup-godot：下载并缓存 Godot（CI 复用）
├─ .github/workflows/      # CI：静态检查、Godot 冒烟、账号服务回归与 Windows 导出
├─ .githooks/pre-commit    # 提交前静态门禁（需 git config core.hooksPath .githooks）
├─ LICENSE                 # 代码许可（MIT）
├─ NOTICE.md               # 素材与文档的版权声明
└─ README.md
```

## 快速开始

环境：Godot **4.7.2**（工程 features 为 `"4.7"`；PRD 版本号也已回写为 4.7.2）。
把 Godot 可执行文件路径写进 `GODOT_BIN`（Windows 的 console 版与图形版都可以）：

```powershell
$env:GODOT_BIN = "C:\path\to\Godot_v4.7.2-stable_win64_console.exe"

# 1) 首次导入资源（生成 game/.godot 缓存，可随时删除重建）
& $env:GODOT_BIN --headless --path game --import

# 2) 启动游戏（启动页 → 标题页）
& $env:GODOT_BIN --path game

# 或者用编辑器打开 game/project.godot 后按 F5
```

单独跑某个场景：

```powershell
& $env:GODOT_BIN --path game res://scenes/levels/level.tscn
& $env:GODOT_BIN --path game res://scenes/ui/title.tscn
```

## 导出 Windows 版

Windows Desktop 预设位于 [game/export_presets.cfg](game/export_presets.cfg)，生成内嵌 PCK 的 x86_64 单文件。发布包排除测试、本地立绘、备份、存档和构建产物。exe 的文件版本需与 `project.godot` 的 `config/version` 保持一致，并写入 `file_version` / `product_version`（当前 `0.2.2.0`）。

三种方式，推荐第一种：

1. **GitHub Actions（推荐）**：`.github/workflows/release.yml` 从 `tools/godot-version.txt` 读取 Godot 版本，按 `tools/godot-sha256.txt` 校验官方编辑器与导出模板，通过静态和 Godot 门禁后导出；随后在 `windows-latest` 上启动一次 exe 做冒烟，冒烟通过后才附到 GitHub Release，冒烟失败时 artifact 仍会保留用于排查。
2. **本机脚本**（需要 `GODOT_BIN` 与约 1GB 模板，首次自动下载）：
   ```powershell
   powershell -File tools\export_windows.ps1
   ```
   产物：`game/build/windows/salvation.exe`。
3. **编辑器**：用 Godot 打开 `game/project.godot` → 项目 → 导出 → Windows Desktop → 导出项目。

发布包已写入文件版本；要消除 Windows SmartScreen 警告，需配置 `WINDOWS_PFX_BASE64` 与 `WINDOWS_PFX_PASSWORD` 两个仓库 secret，CI 会用 `osslsigncode` 做 Authenticode 签名，未配置时跳过签名、警告仍在。升级 Godot 时同步修改 `tools/godot-version.txt` 与 `tools/godot-sha256.txt`（哈希取自 godot-builds 对应 release 的资源 digest）。

## 操作

| 动作 | 键鼠 | 手柄 |
| --- | --- | --- |
| 移动 | A / D | 左摇杆 / 十字键 |
| 跳跃（二段跳） | 空格 / W | A |
| 普攻（地面三连、空中两段） | 鼠标左键 / J | X |
| 闪避（前 3 帧无敌） | Shift / U | B |
| 橙闪突进（K，6 秒 CD） | K | Y |
| 逆鳞范围击退（L，10 秒 CD，2 秒霸体） | L | RB |
| 零点全屏斩（I，能量满可用，吃连击加成） | I | RT |
| 死亡后立即重试（跳过 1.5 秒等待） | R | Back |
| 暂停 | Esc | Start |
| 显示 / 隐藏左下角操作提示 | H | — |
| 调试面板显隐 | F1 | — |
| 调试：无敌 / 秒杀最近敌人 / 传送到 Boss 前 / 冻结 AI / 碰撞形状 | F2 / F3 / F4 / F5 / F6 | — |
| 调试控制台（`god` / `freeze` / `kill` / `warp <x>` / `help`） | `（反引号） | — |

设置面板的「按键设置」可以逐项重绑定键盘或手柄按键，绑定写入 `user://input_bindings.cfg`，可一键恢复默认。手柄 UI 导航使用左摇杆 / 十字键 + A 确认 + B 返回。

夜巡开战后，血条下方显示金色架势条。有效命中按伤害等量积累架势，打满 60 点会打断当前招式，让夜巡跪地 1.6 秒。停攻 3 秒后架势开始回落，切换阶段时清空。

## 雨巷试炼

在标题页选择「雨巷试炼」。清空入口房后，从两条路线中选一条。鼠标可以直接点击，也可以用方向键或 Tab 选中，再按 Enter 确认。

| 路线 | 敌人 | 清场奖励 |
| --- | --- | --- |
| 残巷 | 1 流浪者、1 雨鸦 | 余烬，逆鳞命中后刷新闪避冷却 |
| 断桥 | 2 流浪者、2 雨鸦，带可跳上的高台 | 雷痕，橙闪命中后，下次地面普攻直接打出第三段 |

领取强化后进入夜巡房，入口会回复满血与能量。余烬路线可以在闪避中提前按 L，逆鳞有效命中后也可以提前按 Shift 接闪避。雷痕路线可以在橙闪中提前按普攻，命中且无敌帧结束后直接接重斩。雷痕重斩就绪时会在 HUD 上提示。跳攻保留这次重斩，阵亡会清掉待用重斩，回到本房入口时仍持有已领取的强化。强化与成绩在重开试炼时重置。「继续」恢复原关卡的存档检查点。

## 自动化测试

冒烟测试不依赖画面与音频设备，覆盖 Data / Save / Input / Results / Player / Enemy / Ranged / Level / Boss / Audio / Debug：

```powershell
& $env:GODOT_BIN --headless --path game res://tests/smoke_test.tscn
echo $LASTEXITCODE    # 0 = 全过，1 = 有失败项
```

当前基线为 **334 项断言通过，退出码 0**。冒烟测试和真窗口验收各自创建临时存档，首次写档时自动建存档子目录，测试退出时清理。

一键门禁（静态检查，可追加 Godot 资源导入和回归）：

```powershell
python tools/check.py          # Python / JSON / 文本卫生 / GDScript 基础检查
python tools/check.py --godot  # 追加资源导入、冒烟测试和关卡/标题场景
```

`--godot` 会先导入资源，可以从无缓存的检出目录直接运行。Godot 路径优先用 `--godot-bin`，其次用 `GODOT_BIN`，两者均未设置时使用 PATH。无法运行 Godot 时检查失败。失败时输出失败项（冒烟失败会带具体断言）、引擎错误行和复现命令，完整日志留在 `_backup/check-godot.log`（已忽略）。

运行 `git config core.hooksPath .githooks` 启用提交前静态检查。GitHub Actions 的 `check` 在推送与 PR 上跑静态检查、Godot 冒烟（资源导入 + 冒烟断言 + 关卡/标题场景）和账号服务回归（独立临时库的 5 个 HTTP 用例），与本地 `--godot` 同一条命令；打 tag 时 Godot 部分由 `release` 在导出前执行，`check` 自动跳过以免重复。Godot 由 `.github/actions/setup-godot` 统一下载并缓存。提交前的自审条件见[工程规范](docs/工程规范.md#12-提交前检查清单)。

真窗口自动验收（开窗、注入按键、截图、采帧率，约 40 秒）：

```powershell
$env:SALVATION_SHOT_DIR = "$PWD\_backup\shots"
& $env:GODOT_BIN --path game res://tests/auto_accept.tscn --resolution 1280x720
echo $LASTEXITCODE    # 0 = 44 项全过，截图与 auto_accept.json 在 $SALVATION_SHOT_DIR
```

它覆盖按键到起手、三连伤害、闪避位移与残影、L/I 技能与特效、检查点写档、死亡重试、Boss 激活与破防、结算与帧率；听感与手感仍需按[验收清单](docs/验收清单.md)人工确认。

## 数值调参

所有战斗数值在 `game/data/*.json`，启动时由 `Data` 加载并与内置默认值深合并：

- `player.json`：移动/跳跃、普攻帧数据、技能、能量、受击反馈
- `enemies.json`：近战木桩与远程「雨鸦」（血量、距离带、前摇、投射物速度、硬直、击飞阈值）
- `boss.json`：Boss 血量、阶段阈值、招式与 `posture` 架势参数
- 敌人外观同样走表：`enemies.json` / `boss.json` 的 `skin`（`wanderer` / `raven` / `warden`）与 `palette`（`primary` / `secondary` / `accent` / `trim`，`[r,g,b]` 0–1）；改颜色不用动代码

修改 JSON 后，从编辑器重新运行项目即可应用新数值。`Data.reload()` 只重读内存数值表，现有角色会保留创建时读取的配置。
格式固定为 2 空格缩进（见[代码规约](docs/代码规约.md) DATA-1/DATA-2）。字段缺失回落到 `game/autoload/game_data.gd` 里的 `DEFAULT_*`；类型不对（如把 `move` 写成数字）会告警并保留默认值，不会让角色脚本崩。默认表同时充当 schema：未知字段（拼写错误）和类型错误会记入 `Data.validation_errors` 并让冒烟测试失败，默认表与 JSON 的重叠字段也必须同值（规约 DATA-6）。

## 存档

- 默认路径：`%APPDATA%\Godot\app_userdata\salvation\save.json`，上一份为 `save.bak`，写档中转文件为 `save.old`
- 登录账号使用独立目录 `accounts/<账号 id>/save.json`；退出登录后回到访客存档。账号 id 由账号服务提供，不安全字符会哈希成 `u_<hash>` 目录，避免路径穿越
- 勾选「记住登录」时，会话令牌保存到存档目录的 `account-session.dat`，用本机设备 ID 派生的密钥加密；不勾选则只保存在内存，关闭游戏即丢弃
- 正常运行时可用 `SALVATION_SAVE_DIR` 指定独立存档目录，首次写入时自动创建
- 写档先生成 `save.tmp`，把旧主档改名为 `save.old`，临时档就位成功后才把 `save.old` 轮转为 `save.bak`。替换失败时 `save.old` 改回主档，`save.bak` 全程保留；读档顺序是主档 → `save.bak` → `save.old` → 默认值。
- **检查点自动存档（R11）**：踩到检查点即写档（`progress.checkpoint`），最后一个检查点「神龛」额外记录 `progress.shrine_taken` 并只回满一次血与能量；标题页「继续」从该检查点开始，「开始游戏」清空进度重开；通关后进度自动清空
- 存档字段：`version / gold / best_grade / best_time / clears / settings{bgm,sfx,shake,numbers,tutorial} / progress{checkpoint,shrine_taken}`；`version` 已升到 2，迁移按 `_migrate_0_to_1 → _migrate_1_to_2` 顺序执行，以后加 v3 只需新增一步；字段类型异常按默认值丢弃，不会崩

## 本地账号服务

首次打开标题页先选择「登录 / 注册」或「访客进入」。选择身份后，标题页显示「开始游戏」「继续」和「雨巷试炼」。同一次游戏进程内回到标题页会记住本次选择。登录后使用该账号的独立存档；标题页的「退出登录」会清空本地会话并回到访客存档。

登录账号后还可以「导出账号数据」和「删除账号」。导出会把账号 ID、邮箱和当前存档写到存档目录下的 `account-export.json`；删除会调用账号服务删除账号与全部会话，并清理该邮箱的测试验证码邮件，成功后回到访客身份。删除要求登录会话在 24 小时内，超时会提示重新登录；本地存档目录不会自动删除。隐私与条款见[隐私政策](docs/隐私政策.md)和[服务条款](docs/服务条款.md)。

本机测试账号时，先在仓库根目录运行 `npm.cmd --prefix server/accounts start`。在游戏里填邮箱并点「发送验证码」，然后点「打开测试收件箱」，在最新邮件 JSON 中找 `otp`。把 6 位验证码填回游戏，点「登录 / 注册」。首次验证会创建账号。访客进入可直接在本机游玩。接口和服务配置见[账号服务说明](server/accounts/README.md)。

## 日志与错误提示

- 运行日志默认写到 `user://logs/game.log`；可用 `SALVATION_LOG_DIR` 指定目录，或随 `SALVATION_SAVE_DIR` 落到存档目录下的 `logs/`。单文件超过 5MB 轮转，保留 `game.1.log`–`game.3.log`
- 日志不记录密码、验证码或会话令牌；记录启动、场景、警告和错误。每次启动会检测上次是否正常退出，异常退出会在日志里标出
- 存档写入失败、账号请求失败等玩家可感知的错误会显示在顶部提示条，并附日志路径；设置面板新增「打开日志目录」
- 崩溃不会自动上传。需要排查时请提供 `logs/game.log` 和复现步骤

## 工具链

需要 Python 3.10+ 与 `python-docx`、`Pillow`、`numpy`：

```powershell
python tools/docs/build_prd_v02.py         # 生成 docs/prd/游戏需求文档_v0.2.docx（可传输出路径）
python tools/docs/build_review_docx.py     # 生成 docs/prd/游戏需求文档_v0.1_评审与扩展建议.docx
python tools/docs/annotate_editor.py       # docs/assets/editor_source.png → editor_标注.png
python tools/assets/import_player_art.py   # 绿幕立绘 → game/art/player/idle.png
python tools/assets/make_sfx.py            # 重新生成 game/audio 下的占位 wav
```

常用脚本按自身位置定位仓库根目录。移动脚本后需核对相对路径，`tools/archive/` 用于留存历史脚本。

## 文档

- [架构与逻辑说明](docs/架构与逻辑说明.md)：启动链路、状态机、战斗结算、AI、关卡与 UI 数据流
- [代码审查报告](docs/代码审查报告.md)：按 P1/P2/P3 分级的问题清单、PRD 差异矩阵、修复建议
- [工程规范](docs/工程规范.md)：目录职责、文件归位、流程与测试要求
- [代码规约](docs/代码规约.md)：引用 Godot / PEP 8 / Google JSON / Conventional Commits 的代码级规则（MUST/SHOULD）
- [验收清单](docs/验收清单.md)：PRD 10 条验收到「按键 → 预期现象」的操作步骤，配合 F2–F6 调试键使用
- [试玩记录](docs/试玩记录.md)：R14 真人试玩的评价、关键数据与后续动作
- [迭代计划](docs/迭代计划.md)：R11–R18 的排期、任务卡、检测体系与审查机制
- [隐私政策](docs/隐私政策.md) / [服务条款](docs/服务条款.md)：账号、邮箱、日志与数据删除的约定
- [第三方依赖与许可](docs/第三方依赖与许可.md)：Godot、Node、better-auth 与素材许可；机器可读清单见 [SBOM](docs/sbom.cdx.json)
- [CHANGELOG](CHANGELOG.md)：按 Keep a Changelog 记录的版本变更
- [PRD v0.2 总结](docs/prd/游戏需求文档_v0.2_总结.md)：需求基线（Markdown 版）

## 已知限制

- 技能已补齐 K / L / I 三个；手柄已支持默认映射与按键重绑定，`strings.csv` 仍未落地；音效侧 L / I 暂复用重击声，未单独生成素材。导出预设与 CI 产物已就绪（见上节），本机导出需自行下载约 1GB 官方模板。
- 蓝橙与小怪的动作通过代码驱动。蓝橙使用单张可选立绘，公开版本默认显示同样会动的灰盒角色。
- `audio/sfx/hit_player.wav` 为素材预留，当前没有代码播放；其余音效均已接入。
- 当前待修问题见[代码审查报告](docs/代码审查报告.md)的本轮复审记录。
- Windows 包尚未配置 Authenticode 证书，SmartScreen 仍可能警告；证书 secret 的配置方法见发布一节。
- 账号服务已支持生产环境变量、`/healthz`、HTTPS 反向代理和真实邮件投递，但域名、TLS 证书、邮件服务商与备份仍需部署时提供。
- 「记住登录」用设备 ID 派生的密钥加密本机会话文件，不等同于操作系统凭据库；共用电脑建议不勾选。

## 许可

- 代码（`game/` 下的 `.gd` / `.tscn` / `.json`、`tools/` 下的 Python、根目录配置与脚本）以 **MIT** 发布，见 [LICENSE](LICENSE)。
- 素材与文档图片（`game/audio/`、`game/art/player/`、`docs/prd/`、`docs/assets/`）**不在 MIT 范围内**，版权归作者保留，未经许可不得再分发或商用，见 [NOTICE](NOTICE.md)。
- **角色立绘随仓库提供，但不进发布包**：`game/art/player/` 不再被 `.gitignore` 排除；`export_presets.cfg` 的 `exclude_filter` 仍排除 `art/player/*`，所以导出的 exe 使用灰盒 Body/Eye 占位图形。克隆仓库后如需本地启用立绘，把 `idle.png` 放回该目录即可。
