# 从源码构建聚清漫游（Godot 4.7 Forward+）

本分支仅维护 **Godot 4.7 Forward+** 桌面版（Linux x64 / Windows 10+ x64）。派生二进制资产（`godot/assets/`、`godot/.godot/`、`work/v8/cppExport/`）不会提交到 Git，首次检出后需在本地构建。

## 环境要求

| 依赖 | 用途 | 必需 |
| --- | --- | --- |
| **Godot 4.7.2+**（standard 版） | 导入资产、运行与导出 `.pck` | 是 |
| **Node.js 24** + 本机 **Chrome / Chromium** | 运行 `work/v8/exportCpp.cjs` 无头导出参数化场景 | 是 |
| **Python 3**（全局，含 `numpy`、`Pillow`） | 运行 `tools/buildGodotAssets.py` 等离线工具 | 是 |
| **`zstd`** CLI | 压缩 `campus_param.bin`（SOA） | 是 |
| **Blender** | 仅首次重编 Poly Haven CC0 实拍树木时使用 | 可选 |
| **PyTorch**（CUDA） | 仅重新训练 Generals.io 模型（`tools/trainGenerals/train.py`）时使用 | 可选 |

## 一键构建与测试

```sh
# 安装 Node 导出依赖
npm ci --prefix work

# 执行完整管线：CC0 树木缓存 -> 场景导出 -> DouZero FP16 权重 -> Godot 资产 -> 无头导入 -> 物理测试
python3 tools/buildAllGodot.py --test
```

常用参数：

- `--skip-trees` / `--force-trees`：跳过或强制重建 `.cache/cc0_trees/`
- `--skip-export`：复用已有的 `work/v8/cppExport/`
- `--skip-douzero` / `--force-douzero`：跳过或重新下载转换 DouZero WP 权重
- `--with-students`：额外烘焙并拷贝 `school_day.json` 与 `students.bin`（当前 Godot 客户端默认不读取，省约 21.6 MiB）
- `--force`：强制重写贴图与资产
- `--godot-bin <path>`：指定 Godot 可执行文件路径（默认 `godot`）

## 分步命令

```sh
# 1. （可选）准备 Poly Haven CC0 实拍树木 -> .cache/cc0_trees/
python3 tools/prepareCc0Trees.py

# 2. 无头导出参数化校园 -> work/v8/cppExport/
node work/v8/exportCpp.cjs

# 3. （可选）准备 DouZero FP16 权重 -> godot/assets/models/douzero_wp_fp16.bin
python3 tools/prepareDouzeroWeights.py

# 4. 生成 Godot 资产（BasisU .import、campus_param.bin、occluders、dynamic_props、cloud_noise_3d.bin）
python3 tools/buildGodotAssets.py

# 5. 无头导入并生成 .godot/imported/
godot --headless --path godot --import

# 6. 运行物理回归测试（预期 17/17 PASS）
godot --headless --path godot -- --physics-test
```

> 说明：不要在一条 Shell 命令中并发或连续依赖未释放 GPU 设备的多个 Godot 实例；独立调用 `--import` 与 `-- --physics-test`。

## 本地运行

```sh
godot --path godot
```

首次进入窗口时，`ParametricCampusBuilder.gd` 会调用 `RenderingDevice` Compute Shader 将 `campus_param.bin`（~7.15 MiB）展开为 `ArrayMesh`（在独显上约 ~2.3 s）；荷塘与进德池 HDR 立方体贴图会在首次应用对应天气时按需异步烘焙（约 8 帧完成）。

## 可选：`voxelgi_core.res` 与 AI 模型

- **`godot/assets/gi/voxelgi_core.res`**（约 3.14 MiB）：可在 Godot 编辑器中打开场景后选中 `VoxelGICore` 节点重新烘焙保存；缺失时场景仍可正常渲染，但室内间接漫反射会明显变弱。
- **`godot/assets/models/generals_ffa_fp16.bin`**（约 1.9 MiB）：通过 `tools/trainGenerals/train.py` 训练并导出，可按需在本地生成或复制。

## 导出独立 `.pck`（分发 / Windows 试玩）

在 Godot 编辑器中配置导出预设（`godot/export_presets.cfg`，已 gitignore），在 `include_filter` 中包含：

```text
assets/campus/campus_param.bin, assets/campus/campus_occluders.bin, assets/textures/cloud_noise_3d.bin, assets/models/*.bin, assets/data/campus_data.json, assets/data/materials_meta.json, assets/trees/tree_instances.json, ui/*/*.svg
```

然后执行无头导出（压缩方案 B 下预计约 **125 MiB**）：

```sh
mkdir -p build
godot --headless --path godot --export-pack "Windows Desktop" ../build/shipai_godot.pck
```

在 Windows 上搭配官方 Godot 4.7.2 可执行文件启动：

```powershell
.\Godot_v4.7.2-stable_win64.exe --main-pack .\shipai_godot.pck
```

## 预构建离线资产与自动 Release（Win10+ / Linux）

以下离线资产无法在无 GPU / Blender / CUDA 的 CI 中现场生成，采用**不可覆盖的版本化 Release 附件**托管在 `godot-assets` prerelease 标签下（不进入 Git 历史），并由 `tools/prebuilt_assets.json` 锁定文件名与 SHA-256：

- `cc0-trees-vN.tar.zst`：`.cache/cc0_trees/`（`meta` / `verts` / `indices`）
- `gi-and-ai-vN.tar.zst`：`voxelgi_core.res`、`douzero_wp_fp16.bin`、`generals_ffa_fp16.bin`

后续更新某一组离线资产时，自动递增版本号上传新文件（不会覆盖旧版本，旧 Release tag 始终可复现）：

```sh
# 仅发布新的 GI/AI 包（自动生成 gi-and-ai-v2.tar.zst 并更新 tools/prebuilt_assets.json）
python3 tools/publishPrebuiltAssets.py --pack gi-and-ai

# 先本地试打包查看体积与 SHA-256，不上传
python3 tools/publishPrebuiltAssets.py --dry-run
```

触发 GitHub Actions 自动构建并发布 Windows 10+ x64 与 Linux x64 最大压缩 `.zip` Release（见 `.github/workflows/godot-release.yml`）：

```sh
git tag godot-v0.1.0
git push upstream godot-v0.1.0
```

也可以在 GitHub Actions 页面对 **Godot Release (Win10+ / Linux)** 执行 `workflow_dispatch` 手动触发（默认创建 Draft Release）。
