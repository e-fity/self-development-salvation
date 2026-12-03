# 更新日志

本项目的所有重要变更都记录在这里，格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，
版本号遵循 [语义化版本](https://semver.org/lang/zh-CN/)。

## [Unreleased]

### 计划中

- 生产账号服务部署、备份与签名证书。
- 第二个关卡与更多敌人（M2）。
- 本地化（`strings.csv`）。

### 新增

- 手柄：左摇杆/十字键移动，A 跳跃、X 攻击、B 闪避、Y 逆鳞、RB 零点、RT 终极、Start 暂停、Back 重试；手柄 UI 沿用引擎的 A 确认 / B 返回。
- 设置：新增「按键设置」，10 个动作可逐项重绑定键盘或手柄，写 `user://input_bindings.cfg` 并可一键恢复默认；HUD 与教学提示补手柄键位。冒烟新增 7 条绑定断言（基线 334）。

## [0.2.2] - 2026-12-03

### 新增

- 标题页加入邮箱验证码登录／注册和访客入口。选择身份后可开始、继续或进入雨巷试炼。
- 夜巡血条下方显示架势条。打满后中断招式，夜巡跪地并进入 1.6 秒破防窗口。
- 蓝橙增加跑跳、落地、闪避和挥刀姿态。近战小怪增加步态、举刀与挥刀，雨鸦增加步态和开火后坐。
- 雨巷试炼加入清场选房和夜巡终战，可从标题页进入。残巷的余烬让逆鳞命中后刷新闪避，断桥的雷痕让橙闪命中后接一次地面第三段重斩。
- CI：推送与 PR 增加 Godot 冒烟 job（资源导入 + 冒烟断言 + 关卡/标题场景），打 tag 时仍由发布流程覆盖；Godot 安装抽成 composite action 并缓存，重复运行省去一次约 120MB 下载。
- CI：账号服务的 5 个 HTTP 回归用例接入推送与 PR（`npm ci` + `node --test`，独立 `server` job，使用锁文件缓存）。
- 发布：Godot 版本收敛到 `tools/godot-version.txt`，编辑器与导出模板按 `tools/godot-sha256.txt` 校验；导出后由 `windows-latest` 启动一次 exe 冒烟，失败则不附到 Release。
- 发布：exe 写入 `file_version` / `product_version`（0.2.2.0）；配置 `WINDOWS_PFX_BASE64` / `WINDOWS_PFX_PASSWORD` secret 时用 osslsigncode 做 Authenticode 签名，未配置则跳过。
- 账号：登录后使用按账号 id 隔离的存档目录，访客存档保持不变；标题页新增「退出登录」，退出后回到访客存档并清空本地会话。
- 账号：标题页新增「导出账号数据」和「删除账号」。导出把账号 ID、邮箱与当前存档写到 `account-export.json`；删除会清理该邮箱的测试验证码邮件并失效全部会话，成功后回到访客身份，本地存档目录保留。
- 账号：可选「记住登录」。勾选后会话令牌写入按设备密钥加密的 `account-session.dat`，启动时向服务端校验；退出登录、删除账号或选择访客都会清除。
- 运行日志：新增 `Log` 单例，日志写入 `user://logs/game.log` 并轮转；启动时检测上次异常退出，设置面板可打开日志目录。
- 错误提示：存档写入失败、备份恢复、账号请求失败等玩家可感知错误通过顶部提示条显示，并附日志路径。
- 账号服务：支持 `SALVATION_ACCOUNTS_*` 环境变量、`/healthz`、反向代理信任、生产环境 HTTPS/来源/邮件校验、Resend/Webhook 邮件投递和 SIGTERM 优雅退出。
- 工程：新增 CycloneDX SBOM（`docs/sbom.cdx.json`）和[第三方依赖与许可](docs/第三方依赖与许可.md)清单。
- 数值表：默认表同时作为 schema，未知字段（拼写错误）和类型错误会记入 `Data.validation_errors` 并让冒烟测试失败，不再只留运行时告警。
- 文档：补 `docs/试玩记录.md`；`check.py --godot` 会核对 README 的冒烟基数，数字不一致直接失败。
- 玩家：姿态插值抽到 `player_pose.gd` 的 `PlayerPose`，`player.gd` 只保留状态机与战斗；行为不变（297 条冒烟）。
- 玩家：普攻三连/跳攻时序抽到 `player_attack.gd`，闪避/橙闪抽到 `player_evade.gd`，逆鳞/零点抽到 `player_skill.gd`，`player.gd` 降到 757 行；297 条冒烟不变。

### 变更

- UI：设置面板从运行时 `_build()` 迁到 `settings_panel.tscn`，节点层级和尺寸可在编辑器里调整；脚本只负责绑定存档值、实时应用和关闭写盘。冒烟新增 8 条设置面板断言（基线 305）。
- UI：暂停菜单迁到 `pause_menu.tscn`，关卡与雨巷试炼直接实例化；设置面板从暂停菜单打开时同样走 `.tscn`。冒烟新增 6 条暂停菜单断言（基线 311）。
- UI：HUD 迁到 `hud.tscn`，血条、能量、技能行、Boss 血条/架势、胜利提示、连击和操作提示改为场景节点；脚本只保留每帧写值与显隐切换。冒烟新增 6 条 HUD 断言（基线 317）。
- UI：结算页迁到 `results.tscn`，评价色、六行成绩和按钮改为场景节点，脚本只负责评级、记账与显隐；冒烟新增结算页布局断言（基线 322）。
- UI：标题页迁到 `title.tscn`，身份表单、游戏菜单、登录/登出/导出/删除按钮和页脚都在场景里；脚本保留恢复登录、验证码请求和异步按钮状态。冒烟新增 2 条标题页场景断言（基线 324）。
- 架构：身份切换改为 `Accounts.identity_changed` 信号，`Save` 订阅后切换账号/访客存档、`Settings` 订阅后重新应用设置；标题页不再手动同步两个全局。冒烟新增 3 条身份信号断言（基线 327）。

### 修复

- 门禁：`check.py --godot` 失败时列出失败断言、引擎错误行、复现命令和完整日志路径，不再只回显日志末尾 6 行；日志固定写到 `_backup/check-godot.log`。
- 存档：写档改为 `tmp → save.old → 新主档 → save.bak`，新主档就位前不再删除备份；读档增加 `save.old` 回落，版本迁移改为按 `_migrate_N_to_N+1` 顺序执行。
- 夜巡切阶段时取消旧招式，暂停时冻结出招与破防计时。

## [0.2.0] - 2026-11-23

灰盒 M1 竖切片：启动页 → 标题 → 关卡（近战木桩 + 远程雨鸦 + 检查点）→ Boss 三阶段 → 结算 → 重开/继续。

### 新增

- 启动页（程序化雨幕、任意键/点击/6 秒进入）。
- 检查点自动存档与标题页「继续」；存档 schema v2（`progress.checkpoint` / `shrine_taken`）。
- 技能：L 逆鳞（半径 120、2s 霸体）、I 零点（全屏、按连击加成、需满能量）、能量条与技能冷却显示。
- 战斗反馈：逆鳞环、零点横斩、闪避残影、技能独立顿帧；死亡后按 R 立即重试，Boss 战回门前神龛。
- 远程敌人「雨鸦」：300–450 距离带、0.6s 前摇、直线投射物、命中 0.3s 硬直。
- 敌人程序化皮肤：近战「流浪者」、雨鸦、Boss「夜巡」三套矢量剪影与调色板（`skin` / `palette` 入表，零图片素材）。
- 调试工具包：F2 无敌 / F3 秒杀 / F4 到 Boss / F5 冻结 AI / F6 判定盒、反引号控制台（`god` / `kill` / `warp` / `boss`）、0.15s 输入缓冲。
- 真窗口自动验收脚本（38 项断言 + 9 张截图）、冒烟测试 172 条。

### 变更

- 攻击收招阶段保留 55% 移速、可转向、可跳取消（`feedback.attack_move_scale`）。
- HUD 左下角常驻键位提示（H 隐藏/恢复），教学提示淡出后仍可查。
- 数值表与默认表统一走 `Data`，JSON 固定 2 空格；类型不合法时告警并保留默认值。

### 修复

- 存档原子写：`tmp → save.bak → save.json`，主档损坏时从 bak 恢复。
- `settings` / `progress` 等嵌套字段类型校验，坏档不再让游戏崩溃。
- Boss 三连/跳劈判定盒取自 `combo.height` / `jump.height`；阶段转换期锁招。
- 关卡计时改用帧 delta，暂停时间不再计入成绩。
- 标题页打开设置面板时按 Enter 不再误进关卡；Boss 阶段转换期不再无敌起手。

### 安全 / 隐私

- 公开仓库不包含角色立绘与含立绘截图；提交作者使用 noreply 邮箱。

## [0.1.0] - 2026-11-16

### 新增

- Godot 4.7 灰盒工程：玩家三连/跳攻/闪避/橙闪、近战木桩、Boss「夜巡」三阶段、HUD、结算评分、教学提示。
- 数据驱动数值（`game/data/*.json`）、存档、音频池、震屏与伤害数字。
- 工程门禁 `tools/check.py`（静态 12 项 + 可选 Godot 冒烟）、文档体系与代码审查报告。

[Unreleased]: https://github.com/e-fity/self-development-salvation/compare/v0.2.2...HEAD
[0.2.2]: https://github.com/e-fity/self-development-salvation/compare/v0.2.1...v0.2.2
[0.2.0]: https://github.com/e-fity/self-development-salvation/releases/tag/v0.2.0
[0.1.0]: https://github.com/e-fity/self-development-salvation/releases/tag/v0.1.0
