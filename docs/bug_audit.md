# 聚清漫游（Godot 分支）全面审核与修复记录

- **审核基线**：分支 `godot` @ `456b37d`（本轮修复均在本地工作区完成，未提交 / 未推送）
- **引擎 / 环境**：Godot `4.7.2.stable`（Forward+ Vulkan）/ RTX 5060 Ti（NVIDIA `620.85.02`）/ Linux x64
- **验证总览**：
  - 资产重导出 & 重建：`exportCpp.cjs` + `buildGodotAssets.py`（`Lv2 AABB max_err = 0.000015 m`，材质 `101 → 97` 且 `0` 重名，4 个校园 `.gltf.import` 均关闭 LOD）
  - 离线烘焙：`VoxelGICore` `312×34×272` = **`3.14 MB`**（`34.92 s`，`err=0`）；8× `512×512×6` 无雨丝 HDR 水体 Cubemap = **`70.4 MB`**（`1.41 s`，`err=0`）
  - 物理回归：`godot --headless --path godot -- --physics-test` **17/17 PASS**（含新增 `pond_flagpole_and_wade`，`blocks=13148`）
  - 2K（`2560×1440`）单启动 QA：全部目标机位实拍复核通过，帧率 **`91.4–128.5 FPS`**，零 `DEVICE_LOST`

---

## 一、P0 高优先级

### [x] P0-0：聚清园池塘旗杆 / 东西连道 `r = 11.59` 环状隐形空气墙
- **位置**：`work/v8/src/grounds.js`（原 `L397`：`if(Math.abs(sin(a))>.168)w.hit(0,.35,11.59,.84,.7,.44,0,false)`）
- **现象与修复**：移除池塘外沿 `r = 11.59` 处 86 条 `0.70 m` 高隐形碰撞框（`13,234 → 13,148` 块），同时打通东西向连道与环岛旗杆周边步行通道。`pond_flagpole_and_wade` 实测东连道直通 `x = 9.50`，环岛可绕过旗杆直行至 `(10.50, 3.80)`。

### [x] P0-1：5 盏“悬空幽灵夜灯”（与状元桥中央亮光同源）
- **位置**：`godot/scripts/WeatherAtmosphere.gd`（`_setup_night_campus_lights()`）
- **修复**：移除 `(-2.0, 4.8, 61.5)`、`(0.0, 5.5, -62.0)`、`(-62.0, 5.2, 34.0)`、`(78.0, 4.8, 30.0)`、`(128.0, 5.0, -16.0)` 5 盏半空幽灵灯，改为锚定到真实物理灯具（进德楼门廊顶灯、前坪与东西校道 `5.56 m` 高杆路灯、校门拱门灯、校友园 `lantern()` 灯柱及东校道展廊灯）；共 29 盏夜灯全部距物理灯具 `≤ 3.26 m`。

### [x] P0-2：雨夜室内灯池存在大片“盲区楼栋”
- **位置**：`godot/scripts/WeatherAtmosphere.gd`（`_setup_indoor_luminaire_pool()`）
- **修复**：在原 335 个锚点基础上补全图书馆西/中阅览室、德政楼 1F–6F（含聚菁园咖啡屋与楼梯间）、奥翔楼 / HFI 1F–3F、南北宿舍 1F–7F（含样间）、师生食堂大小餐厅与小卖部、体育馆 1F 门厅/球场/楼梯与 4F 礼堂环廊，锚点总数 **`335 → 550`**（继续复用 20 盏无阴影 `OmniLight3D` 池）。2K 雨夜实拍食堂与奥翔楼 1F 大堂均柔和均匀照亮。

### [x] P0-3：雨丝被烘焙进水体 Cubemap / 探针 + 夜间雨丝逆光截断后 9 盏路灯
- **位置**：`godot/scripts/WeatherAtmosphere.gd`、`godot/scripts/PlanarReflector.gd`
- **修复**：两层 `GPUParticles3D` 雨丝移至独立 **Layer 7（`layers = 64`）**，从 `ReflectionProbe`、`--bake-water` 与镜面相机 `cull_mask` 中排除，并在 `--bake-water` 期间强制关闭粒子发射后重烘 8 张 `512×512` 水体 Cubemap；新增 `_update_rain_lamps()` 按相机距离动态挑选最近的 12 盏 `_night_lamps` 传入 `u_lamp_pos[12]`。

### [x] P0-4：「进德楼 · 门廊及云纹水景」超浅双层叠面与网格穿插
- **位置**：`work/v8/src/forecourt.js`
- **修复**：重做上下双层真实深水盆（下层方池水深 `12.7 cm`、石条分格沉底消除 Z-fighting；上层圆盆水深 `15.7 cm`、镂空圆环石槽），全部水体改为单层朝上平面（`special_surfaces.gltf` 该水景顶点 `460 → 78`，`min_ny = 1.000`）。2K 晴天近景确认折射、倒影与云纹浮雕清晰无穿插。

---

## 二、P1 中优先级隐患

### [x] P1-5：其余 3 个 `.gltf.import` 开启 `meshes/generate_lods=true`
- **位置**：`tools/buildGodotAssets.py`
- **修复**：提取 `disable_gltf_lods()`，对 `campus_shell.gltf`、`campus_indoor.gltf`、`special_surfaces.gltf`、`dynamic_props.gltf` 全部写入 `meshes/generate_lods=false`（`cc0_trees.gltf` 保留 LOD）并完成重导入。

### [x] P1-6：10 个室外 `ReflectionProbe` 盒体穿入室内建筑
- **位置**：`godot/scripts/CampusLoader.gd`（`_build_reflection_probes()`）
- **修复**：精准收缩全部室外探针 AABB（`ProbeTrackField` 等同步避开体育馆，自动化核验室外探针与室内 `> 2 m` 重叠归零），并新增 5 个室内专用探针（图书馆、德政楼、食堂、奥翔楼、体育馆，探针总数 `19 → 24`，全员保持 `AMBIENT_DISABLED`）。

### [x] P1-7：德政楼树冠穿墙 + 外墙窗户缺 GI 烘焙保护 + 奖杯柜玻璃偏雾
- **位置**：`work/v8/src/dezheng.js`、`godot/scripts/CampusLoader.gd`
- **修复**：
  1. 德政楼北侧 5 棵树调整至 `x = -116.85, z = 28.40 + i*4.10` 并移出 `w.elevate(2.16)`（详见下方附加修复），全校 114 棵 CC0 树高墙穿模 `> 0.5 m` 归零。
  2. `CampusLoader.gd` 的 `campus_glass.gdshader` 替换分支补加 `not _is_baking_gi`。
  3. `奖杯 · 玻璃` 透明度单独调清至 `0.16`。

### [x] P1-8：池塘“水上漂”与 2 个历史机位微嵌课桌碰撞盒
- **位置**：`godot/scripts/PhysicsWorld.gd`、`work/v8/src/views.js`
- **修复**：
  1. 新增 `_juqing_pond_height()` 覆盖内池（`-0.52..-1.18 m`）、外环渠（`-0.57 m`）、四条连道（`0.094 m`）及同心踏步环岛（`0.116..0.249 m`），池缘用 `0.55 m` 平滑过渡确保涉水出入无卡阻。
  2. 微调 `view[104]`（`东 505 · 后排斜角门` → `(-0.10, 1.33)`）与 `view[110]`（`东 404 · 放学后` → `(0.24, 1.52)`），两者均完全脱离课桌碰撞盒（`r = 0.28`）。（另注：`view[75]` `聚清园 · 梯形花圃` 贴近栏杆，未列入本次修改。）

---

## 三、P2 轻度细节

### [x] P2-9：卫生间镜面与真墙轻微色差
- **位置**：`godot/scripts/PlanarReflector.gd`
- **修复**：`_mirror_vp` 的 `cull_mask` 从 `0xFFFED` 调整为 `0xFFFBD`（排除 Layer 2 水/镜与 Layer 7 雨丝，保留 Layer 5 `VoxelGICore`）。2K 4F 东北卫生间实拍 `108.7 FPS`，镜内间接光一致且无崩溃。

### [x] P2-10：外围 3 处地点/机位略超出 `VoxelGICore` 边界
- **位置**：`godot/scripts/WeatherAtmosphere.gd`（`_setup_voxel_gi()`）
- **修复**：`VoxelGICore.size` 沿 Z 轴扩展为 `Vector3(312.0, 34.0, 272.0)`（`z ∈ [-144, 128]`），覆盖正门（`z = 117, 121`）与田径场看台（`z = -136.4`），并重烘为 `3.14 MB`。

### [x] P2-11：`CampusIndoor` 的 `45 m` 裁剪在聚清园中庭略偏近
- **位置**：`godot/scripts/CampusLoader.gd`
- **修复**：`CampusIndoor` 与动态教室门 `visibility_range_end` 统一放宽至 `62.0 m`。

### [x] P2-12：上游细小 `'light'` 误标及重复 `舞台追光` 材质名
- **位置**：`work/v8/src/canteen.js`、`work/v8/src/junction.js`、`work/v8/src/auditorium.js`、`work/v8/exportCpp.js`
- **修复**：食堂绿招牌底板与电梯旁刷卡机装饰面板改为 `'paint'`；礼堂 8 道光束共享 4 个唯一命名的 `ShaderMaterial`（`舞台追光 · 1..4`），导出材质总数 `101 → 97`，`materials_meta.json` 重名归零。

---

## 四、2K 实拍复核顺手修复的附加视觉问题

### [x] 附加-1：德政楼北侧 5 棵树悬空于 `y = 2.16 m`
- **位置**：`work/v8/src/dezheng.js`（`L46–L51`）
- **修复**：原循环位于 `w.elevate(2.16, ...)` 内部，而树木实际位于 `x = -116.85`（在 `聚菁园` `x ∈ [-113, -84]` 台地以西），导致树干悬空。将循环移至 `w.elevate(2.16)` 之前后，5 棵树全部落地 `y = 0.00`（`qa_3_dezheng_tree_fixed.png` 复核 `128.5 FPS`）。

### [x] 附加-2：进德楼前坪红色信息牌立柱穿出牌面
- **位置**：`work/v8/src/forecourt.js`（`L93`）
- **修复**：原 `w.wall(-5.36, 1.14, 58.36, .58, 2.18, .58)` 前沿伸出红色牌面（`58.65 > 58.557`）。收为 `w.wall(-5.36, .735, 58.36, .58, 1.37, .28)`（`y ∈ [0.05, 1.42]`、`z ∈ [58.22, 58.50]`），`qa_1_jinde_water_sunny.png` 复核 `105.8 FPS` 干净无穿模。

---

## 五、已确认无异常项（审核基线）

- **碰撞索引与动态绑定**：`13,148` 个 OBB 块 **0 退化块**；`100/100` 教室门、`50/50` 阳台双开门、`2/2` 电梯（轿厢 / 曳引绳 / 6 层厅门）全部精准对齐。
- **NVIDIA `VoxelGI` 崩溃规避红线**：全脚本 **0 处 `GI_MODE_DYNAMIC`**（静态 `GI_MODE_STATIC` / 动态 `GI_MODE_DISABLED`）。
- **Shader Uniform / UI 热路径 / 遮雨覆盖**：全部 GDScript 与 `.gdshader` uniform 名 **0 失配**；UI `_process`/`_draw` **0 热点对象分配**；`RainShelter` 100% 覆盖全部 26 地点与 188 机位。
- **其余树木与雕塑标牌**：114 棵 CC0 树高墙穿模 `> 0.5 m` 归零；`知无涯` 等雕塑碑无文字穿石问题。
