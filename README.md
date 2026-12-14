# 点棋 · 自定义地形 / 自由布局 / 特殊棋盘记谱 / 视野探索

一个棋类玩法实验项目的**精选可复用源码**。主玩法是 3–49 路可调方盘 + 自定义地形模板（围棋 / 五子棋双规则），另有三角形、六边形特殊棋盘与一套环形坐标记谱；`vision/` 下是视野机制的七版原型与结论。

> **在线试玩（地形模板编辑器 + 自由布局，浏览器直接打开）**：<https://ouczhq.github.io/dianqi-terrain-kit/>
> （进入页面后点「立即试玩」，或直接打开 `/play/`；本地可打开 [`showcase-site/play/index.html`](showcase-site/play/index.html)。）
>
> 本仓库是**精选子集**，不是完整的 Godot 工程：不含主菜单场景、安卓工程、联机服务端、打包脚本与密钥。GDScript 核心层可直接拷进你自己的 Godot 4.7 工程；UI 层仅作实现参考。

---

## 目录结构

```
gdscript/
  core/            # 与界面无关的纯逻辑（Godot 4.7，class_name 可直接互引）
    geometry.gd        # 方/三角/六边几何、邻接表、圈层扇区、坐标标签
    terrain_core.gd    # 地形模板归一化、准入判定链、气/提子/自杀/劫
    board_game.gd      # 围棋/五子棋对局状态机、悔棋、棋谱
    share_code.gd      # DQ1 分享码编解码（DEFLATE + base64url）
    terrain_io.gd      # 模板/模板集/布阵/实战 四类 JSON 导入导出与校验
    template_store.gd  # 本地存档（user://terrain_library.json）
    seed_templates.gd  # 内置地形与示例布局
    selftest.gd        # 无头自检（地形/规则/分享码等断言）
  ui-reference/    # Godot 界面参考（依赖工程内 UiKit 与 .tscn，不能单独运行）
    terrain_screen.gd  # 模板库 / 布阵 / 对局 三页
    template_editor.gd # 地形模板编辑器
    board_canvas.gd     # 棋盘绘制、坐标、标记、射线箭头
    free_game.gd        # 三角/六边特殊棋盘对局
    ui_kit.gd / marker_shapes.gd

web-js/            # 旧 H5 版的原生 JavaScript 分模块源码（无构建依赖）
  pc_core.js / pc_rules.js / pc_render.js / pc_app.js
  pc_editor.js / pc_free.js / pc_io.js / pc_share.js / pc_net.js / pc_init.js
  pc.css / pc.template.html
  加载顺序见下文「移植到非 Godot 项目」。

vision/
  minefield-v0.4/          # 视野探索最终推荐形态：扫雷式邻敌数字
    扫雷视野demo_v0.4.html  # 单文件，双击即玩
    规则文档.md             # 逐条复现规格
    src/                   # 分模块源码 + 测试
    artifacts/             # 截图
  README-视野机制探索总结.md # 七条原型路线的结论

showcase-site/     # 本次分享页本身（静态站，可直接部署到任意静态托管）
  index.html
  play/index.html  # 归档的功能完整 H5 试玩版（单文件）
  assets/ vision/
```

---

## 快速体验

1. **试玩地形编辑器**：浏览器打开 `showcase-site/play/index.html` →「地形对局」→「模板库 / 布阵与对局」。
2. **看特殊棋盘记谱**：主菜单「特殊形状棋盘」→ 右侧切三角形 / 六边形，勾选「坐标」。
3. **看视野原型**：打开 `vision/minefield-v0.4/扫雷视野demo_v0.4.html`。
4. **Godot 运行完整工程**：本子集不含 `project.godot` 与场景；请把 `gdscript/core/` 拷入 Godot 4.7 工程，或参考 `gdscript/ui-reference/` 自行搭界面。

---

## 地形模板的数据模型

一个模板就是一份 JSON 字典。核心字段（以「帅」为例，节选自 `gdscript/core/seed_templates.gd`）：

```gdscript
{
  "id": "tpl_shuai",
  "name": "帅",
  "note": "中心上下左右任一格有己方子，才可落子。",
  "controlMode": "pointToCenter",   # none | pointToCenter | rayToCenter | centerToPoints | centerToRay
  "center": {"x": 9, "y": 9},
  "attrs": {
    "permanentForbidden": false,    # 中心永禁着（内置「山」为 true）
    "suppliesQi": true,             # 中心空着时是否供气
    "vision": 0, "spread": 1, "neighborSurcharge": 0
  },
  # 点集 → 中心：每个邻点用相对中心的偏移 + 条件描述
  "points": [
    {"dx": 1, "dy": 0, "need": "own"},
    {"dx": 0, "dy": 1, "need": "own"},
    {"dx": -1, "dy": 0, "need": "own"},
    {"dx": 0, "dy": -1, "need": "own"}
  ],
  "rays": [],
  "pointCombine": "OR",
  "rayGroupCombine": "OR",
  "conditionMode": "allow",
  # 反向控制：中心处于指定状态时，反过来约束邻点/射线
  "reverse": {"enabled": false, "centerState": "none"},
  "color": "#dfa417",
  "marker": "cross"
}
```

射线类模板（如「车 / 炮 / 射线锁」）在 `rays` 中配置方向 `dir`、截取点 `cut`（按第几颗己/异/空子截断、是否含截取点）与段内条件 `conditions`。所有字段的合法取值与归一化逻辑以 `terrain_core.gd` 中的 `normalize_*` 为准。

**落子判定链**（`TerrainCore` / `BoardGame`）：

```
盘内 → 空点 → 地形准入 → 提子 → 自杀 → 劫
```

五子棋模式只走到「地形」，不提子、不判劫、不做终局判定。

### 四类导入导出文件

均为 UTF-8 JSON，顶层用 `format` + `version` 区分：

| 类型 | format | 内容 |
| --- | --- | --- |
| 单个模板 | `terrain.template` | 一个模板完整配置 |
| 模板集 | `terrain.template-set` | 全部自建模板 |
| 布阵 | `terrain.setup` | 边长、盖章实例、内嵌用到的模板 |
| 实战 | `terrain.game` | 盘面、轮次、提子、棋谱、劫基准 |

布阵 / 实战文件会**内嵌用到的全部自建模板**；导入时同 id 但内容不同的模板会另存为新 id，不会覆盖本地模板。

---

## 特殊棋盘记谱法

实现见 `gdscript/core/geometry.gd`。

- **方形**：`列字母 + 行号`，列取 `A–Z` 后续 `a–w`（最多 49），行从 `0` 开始。例：`E9`。

  ```
  label = LETTERS[c] + str(r)
  ```

- **三角形 / 六边形**：`层号 + 扇区(A–F) + 环内序号`，中心点固定 `000`。例：`6F2` = 第 6 层 F 扇区第 2 点。
  - 三角形：六条从中心出发的分区线把每环切成 6 个扇区。
  - 六边形（蜂窝顶点）：沿环绕行编号，第 `r` 层每扇区有 `2r+1` 个点：

  ```
  sector = k / (2r + 1)
  index  = k % (2r + 1)
  ```

棋谱按手记录黑白、坐标、提子与虚着；实战导出额外保存劫基准 `baseline` / `baselineHash`，导入后可重算劫点。

---

## DQ1 分享码

结构（见 `gdscript/core/share_code.gd` 与 `web-js/pc_share.js`）：

```
DQ1 + 类型(T/L/S/G) + 压缩方式(z|p) + "." + base64url(payload)
```

- `T` 模板 / `L` 模板集 / `S` 布阵 / `G` 实战。
- `z` = DEFLATE（浏览器可用 `DecompressionStream('deflate')` 解），`p` = 原始 JSON。
- 载荷与 JSON 导出一致，只省略默认字段；盘面压缩成 `0/1/2` 字符串。
- 解码上限 4 MB，坏码返回中文错误原因。

JavaScript 版无外部依赖，可直接在浏览器 / Node 中复用 `web-js/pc_share.js`（编码用 `CompressionStream`，解码用 `DecompressionStream`）。

---

## 移植到非 Godot 项目

1. **只想要规则**：参考 `gdscript/core/terrain_core.gd` 的判定函数，或直接移植 `web-js/pc_rules.js`、`pc_core.js`（同一套逻辑的 JS 版本）。
2. **只想要分享码**：拷 `web-js/pc_share.js`，或按上文格式用任意语言实现；编解码后的 JSON 与文件格式互通。
3. **想要编辑器交互**：`web-js/pc_editor.js` 是原生 DOM + Canvas 实现，模块按以下顺序拼接（旧 H5 构建脚本的顺序）：

   ```
   pc_core.js → pc_render.js → pc_app.js → pc_editor.js → pc_io.js
   → pc_share.js → pc_net.js → pc_rules.js → pc_free.js → pc_init.js
   ```

   样式为 `pc.css`，HTML 外壳为 `pc.template.html`。
4. **想要视野系统**：`vision/minefield-v0.4/` 是独立单文件，规则文档与 `src/` 中的测试可直接作为重写规格；结论与取舍见 `vision/README-视野机制探索总结.md`。

---

## 开源协议

[MIT License](LICENSE) © 2026 OucZhq。可自由使用、修改、分发与商用，保留版权与许可声明即可。

仓库内截图与棋盘美术仅用于说明本项目；字体等第三方素材未包含在本精选仓库中。

## 说明

- 这是个人项目的归档代码，按「现状」提供，没有配套技术支持承诺；但欢迎 Issue 交流。
- 问题反馈 / 交流：请使用 [GitHub Issues](https://github.com/OucZhq/dianqi-terrain-kit/issues)。早期版本内曾内置 QQ 反馈群，该群已停止维护，请勿再按旧源码中的群号加入。
