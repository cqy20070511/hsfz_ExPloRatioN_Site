# TODO · Godot 4.7 Forward+ 路线图

工程规范与稳定性约束见 [AGENTS.md](AGENTS.md)，构建步骤见 [BUILD.md](BUILD.md)。

## 近期计划

- [ ] **同步上游 `main`（`cea0eaa`）校园更新**：将校友廊闸门、看台后梯、艺术节、新食堂细节与 320 个机位合入 `work/v8/src/`，并适配 Godot 材质、物理碰撞与导览 UI。
- [ ] **学生人群与日程系统迁移**：基于 `work/v8/bakeStudents.cjs` 产出的 `students.bin` / `school_day.json`，在 Godot 端以 `MultiMeshInstance3D` + Compute Shader 骨骼动画接入校园人流（保留 `GI_MODE_DISABLED` 避免 `VoxelGI` 崩溃）。
- [ ] **校园环境音效与交互音**：接入 `AudioStreamPlayer3D`（雨声、荷塘水声、电梯提示音、教室互动与小游戏音效）。
- [ ] **核显（iGPU）运行时平滑优化**：
  - 将运行时 HDR 水面立方体贴图烘焙拆分到 12 帧（两池错峰每帧 1 面），按需关闭 `MSAA_2X` 并缩短远裁面（`420 m → 220 m`）。
  - 增加 `user://water_cache/` 磁盘缓存，避免每次启动重复烘焙 4 种天气的 HDR 立方体贴图。
  - 优化 `ParametricCampusBuilder.gd` 启动期展开耗时（当前独显约 `2.3 s`）。
- [ ] **自动化 Release `.pck` 导出**：在 CI 或独立发布脚本中支持自动打包压缩 `.pck`（约 `125 MiB`）与校验和，并补充 Windows D3D12 实机回归验证。
- [ ] **排查 GPU 退出期残留 Texture RID 警告**：核查运行时 HDR `Cubemap` / BasisU 转码释放时机，消除退出时 `14 RIDs of type "Texture" were leaked` 提示。
