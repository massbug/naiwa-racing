# 《奶团飞车》植被制作源文件

两条赛道的运行数据都已生成。游戏离线加载 `landscape/grove/` 的网格库、实例、接触遮蔽和材质，无需安装 Python。Godot 通过本目录的 `.gdignore` 忽略制作脚本。

## 复现

在 Godot 工程根目录使用 Python 3.12。以下命令在 macOS 上建立独立环境并校验已交付数据。

```sh
python3.12 -m venv ~/.venvs/naiwa-grove
source ~/.venvs/naiwa-grove/bin/activate
python -m pip install -r landscape/grove/authoring/requirements.txt
python landscape/grove/authoring/build.py verify
```

首次完整重建会读取 `sources.json` 中列出的 CC0 模型与材质。下载由系统 curl 执行，核验原始文件大小与 Poly Haven 清单的 MD5。默认缓存目录为 `~/Library/Caches/NaiwaRacing/GroveSource`，可用 `NAIWA_GROVE_CACHE` 更改。原工程的阔叶树皮与法线直接复用。

```sh
python landscape/grove/authoring/build.py all
```

完整重建会更新引擎已经使用的派生文件。Godot 下次打开工程时按既有 `.import` 参数导入纹理。只改种植时可以运行 `build.py placement`，只改材质图集时可以运行 `build.py textures`。运行 `build.py geometry` 会更新几何并重新检查各棵树的净空和位置。

## 工作流程

- `terrain.py` 读取原赛道二进制三角面。路程 s 以米计，横向位置 u 向右为正，世界坐标 Y 向上。高度和坡度取自与 Godot 相同的两个面，反投影用于逐条树根和倒木贴地。
- `foliage.py` 和 `needles.py` 用原始叶片、针枝和透明度构建带边缘扩色的图集。树冠、枝梢和叶丛在独立朝向的弯曲枝面上受光，树干和枝条采用带起伏的管状网格。
- `assets.py`、`trees.py`、`conifer.py`、`understory.py` 和 `plants.py` 生成多级树种、草叶、花簇、落叶与根叉，沿 UV 分区重建蕨叶，处理已有扫描件和法线。几何统一为 Godot 的顺时针绕序。
- `distribute.py` 根据道路、坡度与光照开口，用固定种子生成林带和草甸。桥梁、瀑布、隧道和起终点留出视线。接触遮蔽覆盖 64 米宽、2688 米长的走廊，着色器采样坐标为 `vec2(0.5 + u / 64.0, (s + 128.0) / 2688.0)`。
- `corridor.py` 检查近路树冠在前三档网格上的顶点。较低的枝条通过调整方位或高度让开路线和跳台飞行范围。雪岭起跑段和首弯分别预留了 0 至 20 米、76 至 112 米处的角色采光区，按主阳光方向投影树冠，局部调整遮挡树的大小。更改跳台位置或光照方向后需同步路程列表或太阳向量。
- `audit.py` 重新读取最终二进制包，抽查树冠、根尖、坡面支撑点和隧道净空。它无法代替对游戏镜头的视觉验收。

## 数据布局

`library.rte`、`trail.rte` 和 `pass.rte` 以两个小端 32 位无符号数开头，分别为 JSON 目录字节数与未压缩数据长度。随后是 ASCII JSON 目录和单个 DEFLATE 数据流。

几何按材质连续存储位置、法线、颜色、UV 和索引。实例按 24 米段和物种存储 3×4 矩阵、RGBA 乘数。每条根另有四个地表高度偏差。引擎按四米步长仅更新跨过细节或投影阈值的类目，在两种实例缓冲布局间分别复用节点。
