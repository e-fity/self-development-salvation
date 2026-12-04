# 素材与文档声明

本仓库的**代码**以 MIT 许可发布，全文见 [LICENSE](LICENSE)。

**角色立绘已随仓库提供。** `game/art/player/` 下的 `bluecheng_stand.png` 与 `idle.png` 为 AI 生成素材；导出预设仍排除 `art/player/*`，因此发布包不包含立绘，游戏会回落到灰盒占位图形，不影响运行与测试。

以下随仓库分发的内容**不在 MIT 范围内**：

- `game/audio/`：占位 BGM 与音效（由 `tools/assets/make_sfx.py` 生成）
- `game/art/player/`：AI 生成角色立绘（随仓库提供，不入导出包）
- `docs/prd/`：需求文档（DOCX 与 Markdown）
- `docs/assets/`：评审截图与预览图

除 AI 立绘外，上述素材版权由作者保留，未经书面许可不得再分发或用于商业用途。

## 关于 AI 素材

仓库中的立绘由 AI 工具生成，作者不主张排他版权，也不将其纳入任何开源许可；复用或再分发前请自行确认权利。若要替换为自有立绘，把图片放到 `game/art/player/idle.png`，并确认你拥有该素材的合法权利。
