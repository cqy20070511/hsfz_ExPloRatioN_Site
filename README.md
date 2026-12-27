# 聚清漫游 · 华师附中石牌校区（Godot 4.7 Forward+ 版）

在聚清园走过状元桥，乘观光电梯去东楼五层，去教室看看各班的黑板报，或在东 601 / 东 203 的 3D 一体机前挑战神经网络 AI。这里是一份非官方的校园复原，建筑与班级布景综合了不同年份的素材。

> 本仓库的 `godot` 分支为当前活跃的 **Godot 4.7 Forward+** 版本。其他历史版本已分分支归档：
> - `main`：原版 Web / Unity 2.1（见 release `v2.1`）
> - `cpp`（tag `v0.1.0`）：C++17 + OpenGL 4.5 DSA 桌面版

## 核心特性

- **参数化 GPU 几何解压**：静态校园壳体与室内构件（2,732 图元 / 231,799 唯一实例 / 568 万三角面）以无损 float32 Zstd SOA 格式压缩为 **`campus_param.bin`（~7.15 MiB）**，启动时通过 `RenderingDevice` Compute Shader 一次性展开至 `ArrayMesh._surfaces`。
- **轻量贴图与按需 HDR 水面反射**：漫反射/ORM/法线贴图采用 Godot 内置 **Basis Universal**（UASTC，`~84 MiB` `.ctex`）；荷塘与进德池在切换天气时按需实时烘焙无损 `FORMAT_RGBH` HDR 立方体贴图，磁盘占用 `0 MiB`。
- **Forward+ 光照与四天气系统**：`VoxelGI` + 半分辨率 `SSIL` + `SSAO`、CSM 级联阴影、体积云与雨丝、晴朗 / 落日 / 阵雨 / 雨夜平滑过渡、动态平面水波与镜面反射。
- **3D 可交互教室一体机**：
  - **东 601（高三 1 班）**：Generals.io 24×24 6-FFA 对战（玩家 + 5 神经网络 AI）。
  - **东 203（高二 7 班）**：DouZero 斗地主 FP16 Compute Shader 推理对战。
- **完整漫游与导览**：188 个实景机位、小地图/全校平面图/楼层图、100+ 可开关教室门与观光电梯、第一/第三人称与飞行模式切换。

## 五楼课间

![东南小办公室，左边是电脑和广播台，白色会议桌上摆放着数学周练卷](docs/office.jpg)

在地图上选「东南办公室」，或从东楼五层电梯厅步行进入。靠近会议桌取走周练卷，可以放大阅读；带着试卷走进教室可触发课堂互动。

![学生离开座位围观，后方是一体机与黑板](docs/classroom.jpg)

## 操作按键

| 按键 | 功能 |
| --- | --- |
| `WASD` / `Shift` | 行走 / 奔跑（鼠标移动或拖动环视） |
| `V` | 切换第一 / 第三人称视角 |
| `E` | 场景与 3D 一体机交互 |
| `M` / `L` / `P` | 校园地图 / 楼层图 / 188 机位选择 |
| `R` | 返回状元桥出生点 |
| `F3` / `H` | 调试信息面板 / 隐藏界面 |

## 快速开始

需准备 **Godot 4.7.2+**、**Node.js 24**、本机 **Chrome/Chromium**、**Python 3**（`numpy`、`Pillow`）与 **`zstd` CLI**。详见 [BUILD.md](BUILD.md)。

```sh
# 1. 安装场景导出器依赖
npm ci --prefix work

# 2. 一键导出参数化场景、构建 Godot 资产、导入并运行无头物理测试
python3 tools/buildAllGodot.py --test

# 3. 启动校园漫游
godot --path godot
```

> 派生资产（`godot/assets/`、`godot/.godot/`、`work/v8/cppExport/`）不入库；离线资产管线均在本地重建。历史渲染/物理排查记录见 [docs/bug_audit.md](docs/bug_audit.md)。

## 目录结构

```text
godot/                  # Godot 4.7 Forward+ 工程（GDScript、GLSL/gdshader、场景、SVG UI）
tools/                  # 离线资产管线与 AI 权重脚本（buildAllGodot.py、buildGodotAssets.py 等）
work/v8/                # 参数化校园建模真源（src/、exportCpp.cjs、webSurfaces/、schoolBoards/）
docs/                   # 预览图与 bug 审计记录
.github/workflows/      # Godot 无头导入与物理回归 CI
```

## 素材说明

地图数据来自 [OpenStreetMap 贡献者](https://www.openstreetmap.org/copyright)，遵循 ODbL。另见 [Three.js 许可](THREE-LICENSE.txt)、[表面材质来源](work/v8/webSurfaces/SOURCES.md) 和 [教室板报、课件来源](work/v8/schoolBoards/README.md)。3D 实拍树木资产来自 Poly Haven（CC0），斗地主基线权重源自 DouZero WP（仅下载/转换到本地缓存）。校方、师生及第三方创作的板报、课件、试卷和界面图像权利归各自权利人，尚未逐项核实再分发许可。仓库不含原始个人相册、签名私钥、派生资产包或本机开发缓存。
