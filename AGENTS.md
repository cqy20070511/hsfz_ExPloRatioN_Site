# AGENTS.md

本文件定义 **聚清漫游 · 石牌校区（Godot 4.7 Forward+ 版）** 的核心要求与工程约束。所有参与开发的贡献者与 AI Agent 均须严格遵守。

## 1. 目标平台与技术栈

- **目标平台**：**Linux (x64)** 与 **Windows 10+ (x64)**。
- **引擎与渲染器**：**Godot 4.7.x Forward+**（Vulkan 优先，Windows 自动兼容 D3D12）。
- **脚本与工具链**：
  - 客户端使用 **GDScript 2.0**。
  - 离线资产脚本与训练脚本统一使用系统全局 `python3`（不使用 `.venv`）与 Node.js 24（仅用于执行 `work/v8/exportCpp.cjs` 导出参数化场景）。
- **GDScript 类型标注规范**：索引 `Array`、`Dictionary` 或 `Variant` 返回值时，必须显式标注类型（如 `var x: float = float(d["k"])`），禁止对 `Variant` 使用无类型 `:=` 推导。

## 2. 渲染管线与 NVIDIA `VoxelGI` 稳定性约束

- **防止 NVIDIA Vulkan + `VoxelGI` 崩溃与卡顿**：
  - 保持 `display/window/vsync/vsync_mode=0`（见 `godot/project.godot`）。
  - 全场仅维护单个静态 `VoxelGICore`（`voxelgi_core.res`），半分辨率 `SSIL`（`environment/ssil/half_size=true`）。
  - **所有新增的 3D `MeshInstance3D` 节点必须显式设置 `gi_mode = GeometryInstance3D.GI_MODE_DISABLED`**，禁止使用 `GI_MODE_DYNAMIC`（仅静态 `CampusShell` / `CampusIndoor` 保持 `GI_MODE_STATIC`）。
- **离线/启动期参数化展开与反射**：
  - 静态建筑与室内几何以无损 float32 参数化包 `campus_param.bin`（Zstd 压缩 SOA，Godot **CW** 三角形绕序）存储，启动时通过 `ParametricCampusBuilder.gd` 调用 `RenderingDevice` Compute Shader 分批展开写入 `ArrayMesh._surfaces`。
  - 纹理统一采用 Godot 内置 **Basis Universal**（`compress/mode=4`，`uastc_level=2`；法线贴图保持 `rdo_quality_loss=0.0`）。
  - 荷塘/进德池反射采用按需运行时无损 HDR（`FORMAT_RGBH`）立方体贴图烘焙，不再提交或依赖静态 `water_*.res`。
  - 注意 Godot 4 `PackedByteArray.decompress_dynamic()` 不支持 Zstd，必须使用带精确解压大小的 `decompress(raw_sz, FileAccess.COMPRESSION_ZSTD)`。
- **跨平台 Compute Shader**：
  - 推理与展开使用 GLSL 450 → SPIR-V 的 `RenderingDevice` Compute Shader（兼容 Linux/Windows Vulkan 与 Windows D3D12 转译），避免平台专属图形 API 分支。

## 3. 仓库洁净度与隐私约束

- **建模真源**：`work/v8/src/`（配合 `work/v8/exportCpp.cjs`、`work/v8/webSurfaces/`、`work/v8/schoolBoards/`）为唯一参数化建模真源。
- **禁止提交派生二进制资产**：严禁向 Git 提交 `godot/assets/`、`godot/.godot/`、`godot/export_presets.cfg`、`work/v8/cppExport/`、`build/`、`build-*/`、`dist/`、`.cache/` 或导出后的 `.pck` / `.res` / `.ctex` / `.bin`。
- **隐私保护**：严禁导出或提交本地 `work/v8/webSurfaces/heroFace.webp`。
- **工具目录精简**：`tools/` 仅保留 Godot 资产管线与 AI 权重脚本（`buildAllGodot.py`、`buildGodotAssets.py`、`prepareCc0Trees.py`、`decimateCc0TreesBlender.py`、`prepareDouzeroWeights.py`、`publishPrebuiltAssets.py`、`prebuilt_assets.json`、`trainGenerals/`）。

## 4. 验证与开发流程

- 每次修改几何导出、物理碰撞或核心脚本后，至少执行以下校验（每次命令只运行一个 Godot CLI 进程）：
  - 资产重构建：`python3 tools/buildGodotAssets.py`
  - 无头物理回归测试：`godot --headless --path godot -- --physics-test`（须 `17/17 PASS`，无脚本报错）。
- 涉及渲染/Shader/材质改动时，应在 GPU 窗口下核对关键机位（池塘晴天、东205走廊、池塘雨夜、东203室内）与帧率表现。
- 历史版本（原版 Web/Unity 与 C++17 OpenGL 版）已分别在 `main` 与 `cpp` 分支（tag `v0.1.0`）归档，勿在 `godot` 分支重新引入 C++ / Unity / 网页打包产物。
