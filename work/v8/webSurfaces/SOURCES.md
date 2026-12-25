# 聚清漫游 · 网页材质

使用 [Poly Haven](https://polyhaven.com/) 提供的 [CC0](https://polyhaven.com/en/license) 素材，图片取自各资产的 1K Diffuse、Normal GL、ARM 文件。把颜色按平均亮度校准，保留原校园的颜色，将细节法线的两个分量和粗糙度压入一张线性纹理。

| 来源 | 游戏内用途 |
| --- | --- |
| [Oak Veneer 01](https://polyhaven.com/a/oak_veneer_01) | 课桌椅、书架与门板 |
| [Wood Table 001](https://polyhaven.com/a/wood_table_001) | 深色木件、长椅与床架 |
| [Plastered Wall 05](https://polyhaven.com/a/plastered_wall_05) | 抹灰与漆面微观起伏 |
| [Granite Tile](https://polyhaven.com/a/granite_tile) | 校道、桥面和石材铺地 |
| [Concrete Floor 02](https://polyhaven.com/a/concrete_floor_02) | 大尺度磨损、雨水分布与石材颗粒 |
| [Clean Asphalt](https://polyhaven.com/a/clean_asphalt) | 跑道颗粒的底纹，颜色沿用红绿跑道 |
| [Grass Ground](https://polyhaven.com/a/grass_ground) | 草地及运动场 |

## 东南小办公室

- mathWeekly.webp 取自[扬中市第二高级中学 2025–2026 学年高一下学期数学周练 3](https://www.biganshijuan.com/gz/45371.html)公开预览第一页，仅作游戏道具示例。保留原校名及图形。

## 渲染与维护

- 材质参考 [Epic 的物理材质参数](https://dev.epicgames.com/documentation/en-us/unreal-engine/physically-based-materials-in-unreal-engine) 和[反射环境](https://dev.epicgames.com/documentation/en-us/unreal-engine/reflection-environment?application_version=4.27)。网页使用 Three.js 标准材质。石材按世界坐标混合两组纹理，雨棚、敞廊和地面积水共用遮雨范围。
- `src/plantingLayers.js` 根据原有树位生成 4 类树形，分别使用近景和远景几何。主镜头逐树裁剪，更新阴影和离线采样时保留完整树群。草丛按 14 米见方分区，触屏模式降低密度。
- `places.webp` 来自当前校园的 24 个环境采样点。每格 512 × 512，按 6 列 4 行排布。取样位置见 `src/probeSites.js`，采样顺序与 `src/reflections.js` 的编号对应。区域图集用于窗户、金属、雨中地面和远景，人物与门扇的变化不会实时写入图集。
- `src/planeReflections.js` 在靠近并看向荷池或洗手间镜面时绘制反射。水面目标最长边 640 像素，静止时可复用至多 66 毫秒，移动视角时立即重画。水面只绘制内院相关建筑和近处人物，洗手间只绘制对应空间和近处人物。触屏设备上的水面用区域图集，镜面最长边 480 像素。
- `lighting.rgba.gz` 包含 456 × 52 × 408 个采样点。四个通道分别存储天空可见度、灯光间接照明、可见天空方向的 X 和 Z 分量。旧的 `indirect.rg.gz` 不再打入网页。材料、人物和学生着色器共用相同的采样范围。

在 `work/v8` 中运行 `node prepare20.cjs web` 即可使用已有材质与光照生成离线版。
