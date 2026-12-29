# 制作与核验手册

游戏直接读取工程中已经生成的资源。本目录由 `.gdignore` 隔离，运行游戏无需开发工具。修改路线、材质、角色或镜头后，可以用下面的流程检查结果。除特别说明外，在 Godot 工程根目录执行。这里的示例使用 macOS 和 zsh。

```sh
export GODOT=/Applications/Godot.app/Contents/MacOS/Godot
export ROOT="$PWD"
export WORK=$(mktemp -d "$HOME/naiwa-work.XXXXXXXX")
"$GODOT" --headless --path . --import
```

地形、拍摄和后期工具在本机使用 Python 3.9.6、NumPy 2.0.2、SciPy 1.13.1、OpenCV 4.13、Pillow 11.3、fontTools 4.60.2。视频需要 ffmpeg、ffprobe 和 libx264。C++ 工具需要支持 C++17 的编译器。植被和 Blender 工具各自有独立的 Python 环境。拍摄工具默认将窗口放在 3500,4100，用 `POS=40,40` 可以改变位置。

## Android 轻量包

在工程根目录运行 `production/tools/android_build`，默认生成调试包。脚本用 Python 3 在临时目录准备手机资源，再用 Godot 无头导入、跑比赛自检并导出。GitHub 的 Android 构建也走相同流程。Godot 编辑器里直接导出仍会用原始资源。

正式版沿用发布密钥。通过环境变量设置 `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`、`GODOT_ANDROID_KEYSTORE_RELEASE_USER` 和 `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD` 后执行以下命令。

```sh
production/tools/android_build --release dist/NaiwaRacing-Android-arm64-mobile.apk
```

默认限制地形和植被贴图最长边为 1024 像素，天空、远山、标志和部分地表遮罩为 2048 像素。角色、车辆和界面沿用原资源。重新启用旧地形贴图时请核对 [android_stage.py](tools/android_stage.py) 中的排除清单。需要对比原始画质时，在输出路径前加 `--full`。

### Android 启动着色器

本地 `production/tools/android_build --release` 和 [Android 构建工作流](../.github/workflows/android.yml) 都先导出未签名的 arm64 APK，再用 [bake.py](android/bake.py) 加入 Godot 4.7.2 Forward Mobile 的 Vulkan 缓存。Godot 内置的 `shader_baker/enabled` 保持关闭，纯无头导出时没有 RenderingDevice。脚本同时更新 APK 和 `assets/assets.sparsepck` 索引，逐项比对原始内容。CI 计算包含预编译库的签名校验摘要，本地打包在注入后使用 Android SDK Build Tools 执行 zipalign、签名及验证。可通过 `ANDROID_HOME` 指定 SDK。调试包和编辑器直接导出不走这一步。

首次构建从 [移动端预编译库](android/godot-4.7.2-mobile.zip.xz) 恢复 131 份记录，含 33 份公共记录与 FP16、FP32 各 49 份场景记录。后续构建优先复用 `.godot/naiwa-shaders/vulkan`，可用 `NAIWA_SHADER_CACHE` 指定缓存根目录。CI 独立缓存这份已解压的库，键包含库和装配脚本的摘要。命中时仍校验模板、库及着色器容器，数据损坏时从固定库恢复。两个路径都无需渲染。版本号、签名和玩家存档不进入着色器缓存。构建日志的 `prepare_ms` 是校验模板与准备着色器的时间，`total_ms` 还包括注入与验包。

Godot 按设备能力及着色器源码哈希选择记录。未覆盖的材质和后续新增的着色器仍由设备编译。更换引擎或启动场景时，检查首帧和随后预载赛道的阶段。更新预编译库时，以未注入缓存的正式导出包在两个独立、干净的 Android 测试环境中启动，保持默认画质。在 FP16 和 FP32 设备上分别等到教学进入转向步骤，再收集 `files/shader_cache` 下的记录，不要收集 `files/vulkan` 中设备专属的管线缓存。不要清除玩家设备数据。

教学、菜单和发车倒计时会调用 `Stage.prime()`，逐帧预载未显示的赛道区块。Android Vulkan 在加载画面期间通过 [stage.gd](../landscape/stage.gd) 提前创建并隐藏雪岭终点的 `alpsFinish` 和 `alpsBase`。引擎此时读取横幅、距离牌和护栏布的预编译着色器，驱动也可以提前为实际网格创建管线。进入赛道后复用这两个区块，仍按车手位置控制显示。更新 [timing.gdshader](../landscape/timing.gdshader) 时，同步核对 `bake.py` 中的 `FINISH` 与两种精度的实际文件名。

```sh
python3 -B production/android/bake.py "$WORK/mobile.zip.xz" --freeze \
  "$WORK/fp16/shader_cache" "$WORK/fp32/shader_cache"
python3 -B -m unittest discover -s production/android -v
```

替换库时同步更新 `PROFILE_HASH`、`PREPARED_HASH` 和覆盖测试。更换导出模板时重新核对 `ENGINE_HASH`、着色器分组和文件格式。复测时在同一设备上交替全新安装相同签名的基础包与预编译包，比较 `Naiwa startup` 中的 `total`，同时检查首帧和进入转向教学后新建的 `*.vulkan.cache` 数量。Android Activity 启动时间不代表游戏首帧。

### 手机触控

在头像上左右滑动或点按选车。左下摇杆轻推微调，推到边缘打满方向，松手回正。按住摇杆左上方的后视镜可回望。默认自动油门，高速转向时按住刹车可漂移，刹车键外圈显示蓄力进度。闪电键显示氮气余量，橙色技能键在冷却时显示剩余秒数。奶鼠和奶蛙另有副技能。

在比赛画面右上方空白处拖动可环视，松手后约 0.4 秒回正。相机键切换固定视角，后视镜键按住回望。

选车页「设置」和暂停页「驾驶设置」都可以调节转向灵敏度、按键大小、油门、画质和性能模式。切换到手动油门后，右下角会多出油门键。偏好保存在 `rally.cfg` 中。

手机载入和选车页目标为 30 FPS，暂停与结算页为 15 FPS。比赛中「均衡」和「画质优先」最高 60 FPS，「省电」最高 30 FPS。Android 10 及以上在提供热状态时，中度发热将比赛上限调整为 45 FPS，严重发热降至 30 FPS，临界状态自动暂停。降温稳定 15 秒后逐级恢复。「画质优先」在中度发热时保留更多三维渲染像素。贴图与触控界面的分辨率不随温度变化。

在完成导入的工程根目录运行下面的无头测试，可检查摇杆、双指操作、触控取消、设置读写和不同屏幕比例的按键位置。

```sh
NAIWA_TOUCH=1 "$GODOT" --headless --audio-driver Dummy --path . --script "$ROOT/production/tools/touch_test.gd"
NAIWA_TOUCH=1 "$GODOT" --headless --audio-driver Dummy --max-fps 60 --path . --script "$ROOT/production/tools/mobile_test.gd"
```

## 回归

```sh
"$GODOT" --headless --path . --script res://race/check.gd
"$GODOT" --headless --path . --script "$ROOT/production/tools/suspension_check.gd"
production/tools/input_test
```

第一项验证车手、赛制、赛道、动作和事件。第二项独立投影四个轮位，分别报告公路、林道和隧道的接触高度差。它测量约定轮位到目标表面的垂直残差，跳台后沿和路缘外的样本另行处理。

第三项启动完整载入页，用 Godot 窗口内的输入事件操作菜单和比赛，验证四种视角、暂停、回望、三档画质、静音、重载和返回选车。测试使用临时用户目录。为缩短首次编译，默认只复制已有的本游戏 Metal 着色器缓存，不读取玩家的纪录。设置 `NAIWA_INPUT_CACHE=''` 可以跳过复制。不要把编辑器的这份缓存放进导出的应用。

## 角色与载具

[仓库内](blender/工坊导出工具/README.md) 及交付目录「建模」下的 Blender 工坊自带贴图、动作、驾驶舱和分离件。导出说明见「工坊导出工具/README.md」。在 Blender 修改后先独立导出，再执行以下比较。BUILD 是包含 manifest.json 和 vehicles 的输出目录。

```sh
"$GODOT" --headless --path . --script "$ROOT/production/tools/scene_audit.gd" -- "$BUILD"
```

工具把工程内和重建后的 15 份 .scn 解成节点和网格。payload.json 核对节点层级、变换、网格数组、表情、静止骨架、蒙皮绑定和着色器路径。外部贴图用导出清单的 SHA-256 另验。Godot 保存临时资源时会写入资源标识，所以 .scn 的文件校验值允许不同。这个比较用于重建同一版本，艺术家主动改动的节点也会列入差异。

## 地形与路面

已有两条 2.4 km 路线和已导入的源贴图。以下制作命令会重写派生数据，适合在工作副本中运行。先将交付目录「工程/地貌与路面制作素材.zip」中的 assets 解压到工作目录，也可在空目录运行 `python3 production/tools/sources.py "$WORK/assets" --fetch`。下载只针对清单中缺少的原始文件，现有不同版本不会被覆盖。来源与署名见 [Materials.txt](../licenses/Materials.txt)。

```sh
export NAIWA_SCANS="$WORK/assets"
export TABLES="$NAIWA_SCANS"
python3 production/tools/sources.py "$NAIWA_SCANS"
"$GODOT" --headless --path . --script "$ROOT/production/tools/route_table.gd"
python3 production/tools/survey.py
```

- route_table.gd 采样解析路线，生成 alps.f32 和 pine.f32。survey.py 复核两档山体的接缝和公路净空。
- massif.py 使用两个高程块、山谷形变、侵蚀、积雪、地形自遮蔽和可见性采样生成分块山体。treeline.py 根据各自 LOD 的三角面投放远处树群。更换高程输入时请在新的工作目录执行，避免误用已有的 swiss.f32。
- 烘焙路面时先生成粗糙度、法线和高度通道，再生成维修区、林地湿度和接触数据。furnish、timing、waters、verges、benches 和 camp 分别处理路侧工程、计时设施、水体、路肩、山坡与终点。它们依赖当前 .rte 原始路网，不能单独从中心线推导一条全新的赛道。
- route_pack.py 只负责从旧路线包中剔除已经替换的树木和草，不更改保留的网格。原始坡道位置、跳台和比赛规则仍在 [track.gd](../race/track.gd) 中。
- 资产生成顺序如下。若修改了树木的几何与种植，请先运行[植被重建工具](../landscape/grove/authoring/README.md)，再重新执行 benches 和 camp。字体、图标、头像和音频见[界面制作说明](../ui/authoring/README.md)。

```sh
(cd "$NAIWA_SCANS" && python3 "$ROOT/production/tools/massif.py" && python3 "$ROOT/production/tools/treeline.py")
python3 production/tools/survey.py
python3 production/tools/bake_surfaces.py
python3 production/tools/import_textures.py
for task in furnish timing_graphics timing waters verges benches camp
do
  python3 "production/tools/$task.py"
done
python3 production/tools/billow.py
"$GODOT" --headless --path . --import
```

隧道反射使用场景内六个 90° 视角。为保留灯具高光，将线性曝光缩小到 1/8，重投影时恢复。天空的高云条带使用工程中的 cumulus.jpg。需要重算时，在单独的工作目录将 clouds.cpp 编译为 C++17 可执行程序，以参数 7680 运行，再把生成的 skyc7680.raw 传给 recover_clouds.py。

```sh
export BAKE_CUBE="$WORK/cube"
"$GODOT" --path . --resolution 512x512 --position 3500,4100 --audio-driver Dummy --disable-vsync --fixed-fps 30 --script "$ROOT/production/tools/bake_gallery.gd"
python3 production/tools/bake_gallery.py "$BAKE_CUBE"
"$GODOT" --headless --path . --import
```

## 同机位对照

```sh
production/cinema/shoot locked "$WORK/locked"
python3 production/tools/locked_report.py "$WORK/locked"
"$GODOT" --headless --path . --script "$ROOT/production/tools/lens_audit.gd" -- "$WORK/locked"
```

baseline.bin 记录旧版机位、视角和近裁剪面。baseline.json 是对应的原始采样。compare.gd 让画面在每个机位稳定 12 帧，关闭瞬时速度模糊，再保存 1920 × 1080 PNG。只看少数机位可将 `'grid,boat,pass,grove,turn,peak,splinters,charred,mouse-out'` 作为第三个参数。使用 compare 模式可以生成新的、未锁机位的基线。不要把这些静置的对照帧当成连续驾驶录像。演示里新增的奶鼠恢复段改变了后续两处镜头的全片时钟，验收脚本核对局部时间和车辆状态。

## 游戏录像和宣传片

拍摄目录必须在工程外且尚未创建。正式拍摄时只运行一个 Godot 录制进程。脚本不会写入玩家的纪录。比赛使用固定种子 1617。pilot.gd 只提供方向、加速、氮气、技能等输入，以及预定的视角切换。车速、碰撞、排名和冲线均由原游戏计算。

```sh
export M="$WORK/movie"
RES=1920x1080 production/cinema/shoot live "$M/rush-snow" regatta
python3 production/cinema/encode.py "$M/rush-snow" "$WORK/snow.mp4" --preset slow --crf 14
```

将 regatta 换成 descent 可录雾林第一人称，switchback 为奶蛋四视角隧道。live 使用高画质、垂直同步与真实时间。示例指定 1920 × 1080 窗口，未设置 RES 时默认为 1440 × 810。录制器异步读回画面并读取游戏音频总线混音。1080p 下每趟预留 34 GiB 临时空间，810p 下预留 20 GiB。clock.csv 记录实际帧间隔。编码后核对每帧时间戳，录制过程有丢帧时会中止。机器负载和帧时间会影响操控采样和结果。

保留原始 PAM 和 clock.wav 直至编码验证完毕。按照 [collect.py](delivery/collect.py) 中的 01–03 文件名把三个 MP4 放入工作目录的 release/影片，对应的录制目录分别为 movie/rush-snow、movie/rush-forest 和 movie/rush-gate。运行以下命令。check_film 会用实际输出分辨率比较选定的原始帧，check_live 会将全部 MP4 帧与对应的 1080p PAM 分别按面积降采样到 320 × 180 比较，另对左右声道做零延迟比较。

```sh
python3 production/delivery/collect.py "$WORK" live
python3 production/delivery/check_film.py "$WORK" 1 2 3
python3 production/delivery/check_live.py "$WORK" 1 2 3
```

以下流程以固定步长从引擎输出极致档画面，包含比赛、演示、指定退赛和三组宣传摄影。每个动态镜头使用连续原始帧。成片中的 60p 只表示输出速率。宣传素材的摄影和摆车在 director.gd 中单独完成。操作指南中的 V 键只播放 reel.gd 的游戏内演示。

```sh
for take in regatta descent switchback
do
  production/cinema/shoot race "$M/full-$take" "$take"
done
SNAP_STRIDE=70 SNAP_MARKS=48,208,318,348,409,437,461,489,544,586,733,860,944,1192,1252,1309,1328,1354,1376,1488,1612 production/cinema/shoot race "$M/full-reel" reel
production/cinema/shoot incident "$M/incident"
production/cinema/shoot film "$M/set1" 'peaks,oak,rim,eye,flag,soy,oval,skiff,tin,cart'
production/cinema/shoot film "$M/set2" 'spring,waterwall,creek,slip,gale,marshal,brake,meadow,needles,ford,rain'
production/cinema/shoot film "$M/set3" 'banner,home,spark,gorge'
for take in full-regatta full-descent full-switchback full-reel incident
do
  python3 production/cinema/encode.py "$M/$take" "$WORK/$take.mp4" --preset medium --crf 14
done
mkdir -p "$M/score"
(cd "$M/score" && python3 "$ROOT/production/cinema/score.py")
python3 production/cinema/cut.py "$M" --board
python3 production/cinema/cut.py "$M" "$WORK/奶家国度.mp4" --remix
```

check_capture.py 检查 AVI 数据包、活动镜头是否有重复帧、音频采样长度以及与引擎截图的差异。出现失败时保留日志并重拍该段。edit.py 定义 38 个剪辑点，type_rally.py 排版字卡，mix.py 将游戏内立体声与本项目的重新编曲混合。delivery 中的程序用于本次归档。实时录像按里程、视角与腾空状态选择时间最接近的画面，时码由 clock.csv 决定。固定步长录像的取样编号对应交付的具体镜头，调整后应根据 frame.csv 更新 collect.py 中的取样清单。画廊直接在本地浏览器打开，不需要服务器或网络。

## 导出与独立性能测试

```sh
production/tools/mac_build "$WORK/奶家国度.app"
production/tools/metrics "$WORK/default" "$WORK/奶家国度.app"
NAIWA_HOME="$WORK/default/profile" RES=1920x1080 production/tools/metrics "$WORK/large" "$WORK/奶家国度.app"
```

测试程序在独立用户目录中启动实际应用。默认启用 CoreAudio 和垂直同步，降低测试进程的最终输出音量，保留整个混音图。不会采集麦克风或桌面。默认比较两条路线的三档五人赛，使用相同车手和驾驶策略，CSV 写盘在每趟结束后。测试程序会向游戏提供模拟方向量，与录像脚本的离散按键有区别。采样基于真实时钟，计时起点是倒计时结束，终点是冲线。可以用下面的命令缩小范围。

```sh
NAIWA_RUNS='[{"name":"high-grove","driver":4,"level":1,"trail":true}]' production/tools/metrics "$WORK/forest" "$WORK/奶家国度.app"
python3 production/tools/frame_report.py "$WORK/forest" --save --details
```

### 首屏、声音与 Q / E 切换

把 `APP` 指向已解压的游戏。下例给测试进程独立的用户目录，并将音频采集点放在游戏输出衰减之前。测试程序使用 CoreAudio，只记录游戏混音。它依次触发 12 次 Q / E、静音、取消静音和起步。两次启动各自使用空白存档，保留系统的 Metal 缓存与音量设置。

```sh
APP="$WORK/奶家国度.app"
for kind in standard desktop; do
  root="$WORK/start-$kind"
  mkdir -p "$root/home/Library/Application Support" "$root/home/Library/Logs"
  set -- --switch-check
  if [ "$kind" = desktop ]; then set -- "$@" --maximized; fi
  HOME="$root/home" CFFIXED_USER_HOME="$root/home" TAKES="$root" \
    "$APP/Contents/MacOS/$(plutil -extract CFBundleExecutable raw "$APP/Contents/Info.plist")" --resolution 1440x810 --quit-after 2500 -- "$@"
done
```

`keys.json` 区分按键进入处理器、处理完成和引擎绘制帧的时间。`monitor.wav` 是 48 kHz 双声道 PCM。按键延迟取事件开始到下一次 `frame_post_draw`，不包含系统合成与屏幕扫描时间。起声时间相对于总线开始采集，不能当成双击到听见声音的耗时。

有相同探针记录的修复前版本时，下面的命令生成离线画廊的启动对照数据。交付版画廊另需三组性能测试（810p、1080p、大窗口）、影片、安装盘和签名核验记录。生成时校验两份安装盘的 SHA-256、来源和公证状态。

```sh
python3 production/delivery/startup.py "$WORK/start-before" "$WORK/start-standard" \
  --desktop "$WORK/start-desktop" --target "$WORK/release"
```

### 植被更新与帧时间

植被分区长度 24 米，每前进 4 米跨过一组 LOD 判断边界。Godot 4.7.2 的 [RD MeshStorage](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/rendering/renderer_rd/storage_rd/mesh_storage.cpp#L1666-L1757) 在更换网格时可读取整个实例缓冲区。grove.gd 与 benches.gd 先对刚分配的空 MultiMesh 访问一次变换，再批量写入数据，借助当前引擎的 CPU 实例缓存计算包围盒。要复核此行为，请把相邻记录中 round(s / 4) 变化的样本与其余样本分开比较。当前实现依赖此版本的引擎细节，更换引擎后需要重测。交付目录的「核验/缓存复核」附有同样画质与里程下的样段数据、补丁和复算脚本。

### 桌面启动与着色器预编译

Mac 的双版本打包、库匹配和离屏启动对照测试见 [macOS 制作说明](macos/README.md#安装版本)。`production/tools/mac_build` 单独导出的通用版也默认携带按设备加载的 Apple9 库。需要采集新库时先用 `NAIWA_PRECOMPILE=0` 导出空白基线，避免只采集到缺失的变体。

桌面打包默认在 `.godot/naiwa-shaders/` 保存经过校验的着色器数据。用 `NAIWA_SHADER_CACHE` 可指定单独的缓存根目录，首次测量时指定一个新目录，第二次沿用该目录。构建仍会导出最新游戏数据并校验成品，缓存中不保存游戏包、存档和设备专属的管线缓存。CI 的资源导入缓存与着色器缓存互相独立。

Windows 流程先用 Linux 无图形导出基础包，再在 Windows 上装配 DXIL。可用 Windows Python 3.14 对新导出的基础包运行以下命令。每次执行都需要一份尚未装入 DXIL 的 PCK。

```powershell
python -B production/windows/bake.py 'build/NaiwaRacing.exe' --report startup.json
```

缓存键包含引擎代码和运行库、打包工具、导出后的项目设置、场景、材质、着色器、包含文件及可能动态生成材质的脚本。EXE 中的图标与版本资源不参与计算。少数纯界面、音效与玩法脚本列在 `bake.py` 的 `NON_RENDERING` 中。给它们添加渲染职责时需移出列表，源码缺失或出现渲染相关关键字时也会自动纳入缓存键。

Godot 在全新机器上导出 `launch.tscn` 和 `rally.tscn` 时会重新生成场景内部 ID。计算缓存键和 `game_catalog_sha256` 时，仅对这两个场景的本地资源 ID 及节点 ID 做归一化。遇到未知格式时按原始数据计算。包内仍保留本次导出的场景，整包 `pack_sha256` 因此可能不同。对比相同源码的两次构建时，检查 `game_catalog_sha256` 和 `shader_sha256` 是否分别一致。核对某次构建的下载文件时，使用该次构建的 `pack_sha256`。

未命中时，在未激活的独立桌面运行正式 EXE，从首次教学收集 DXIL，再用另一个空白存档复测。要求画质一致、场景缓存命中、未命中次数与新写入的场景缓存文件数都为零，才保存结果。命中时会验证归档、内容摘要、DXIL 容器、根签名与复测记录，再把着色器加入本次基础包，逐项校验原始文件。损坏时重新采集。构建报告保存在 `windows-startup`，`cache=hit` 时 `launches=0`，`prior_base` 仅保留上次基线数据供单独测试比较。Mac 交叉导出只生成 Windows 基础包。

在 GitHub Actions 手动运行 Windows 构建时，勾选 `check_startup` 可在打包完成后用一台新虚拟机测试最终 ZIP。常规命中时不启动游戏。比较打包速度时记录 `export` 开始到 `build` 完成的时间，另列独立启动测试。

在 GitHub Actions 手动运行 `Build Windows (headless)` 时勾选 `benchmark`，可以另用六台全新的 Windows 虚拟机分别启动基础包与解压后的最终 ZIP，每台仅启动一次。汇总步骤核对渲染器和画质，列出每组三次实测及中位数。`launch_to_visible_ms` 从创建进程计到教学画面完全显示时写出报告，排除解压和退出时间。`total_ms` 从引擎计时开始算到首个 3D 帧提交，`first_3d_ms` 只计该帧的耗时。测试禁用音频输出，在未激活的独立桌面上运行 D3D12。软件适配器的结果不能推算玩家显卡上的秒数。

### 更新 M3 着色器库

默认 mac_build 使用官方通用模板，关闭 Godot 内建的 shader_baker。本机验证中，4.7.2 的内建预烘焙曾产生不含有效阶段的着色器容器。项目将验证和缓存装配放在 [metal_catalog.py](tools/metal_catalog.py) 中，避免修改 Godot 可执行程序。此脚本只兼容标准版 4.7.2 的未加密 PCK v4。更换引擎版本时请先测试通用版。相关记录见 [Godot issue 124539](https://github.com/godotengine/godot/issues/124539)。

从没有预烘焙库的应用运行一次完整的 metrics，然后用这次测试独立生成的 shader_cache 建库。下面的编译路径需要与目标机相同的 M3、macOS 26、Metal 4、Xcode Metal 工具链和 libzstd。只在开发机上需要这些工具。

```sh
export NAIWA_CATALOG="$WORK/default/profile/Library/Application Support/Godot/app_userdata/奶蛙飞车/shader_cache"
export NAIWA_METALLIB="$WORK/air"
production/tools/mac_build "$WORK/M3/奶家国度.app"
codesign --verify --deep --strict --verbose=2 "$WORK/M3/奶家国度.app"
```

脚本从实测命中的 MSL 离线编译 Apple 库，同时保留 MSL。写回前重新读取目录，逐项比较其余资源的摘要。内置库不能覆盖所有可能的渲染状态，系统仍要建立管线。不同 Mac 的实际启动时间与图形驱动缓存有关。交付目录中的性能数据只适用于注明的设备和设置。

## 连续同机位画面

「动态同机位」的两路画面都是独立运行的场景。它能区分路面、景物、光影与动作的变化。体验新版的镜头反应请看标准比赛入口或第 01–03 号录像。

旧版请用备份的工作副本。在该副本的 override.cfg 中使 Movie Maker 输出尺寸和编码质量与新版相同。仅传入命令行窗口尺寸会导致旧版 AVI 保持 1440 × 810，即使视口截图为 1920 × 1080。下列尺寸只对电影录制生效，不改变普通窗口。

```ini
[display]
window/size/window_width_override.movie=1920
window/size/window_height_override.movie=1080

[editor]
movie_writer/video_quality=0.972
```

把 PREVIOUS 设为旧版工作副本的绝对目录。下列命令中的 M 沿用本手册的拍摄目录。

```sh
PROJECT="$PREVIOUS" production/cinema/shoot twin "$M/twin-a"
BASE_LENSES="$M/twin-a/reference.bin" production/cinema/shoot twin "$M/twin-b"
python3 production/cinema/twin.py "$M/twin-a" "$M/twin-b" "$WORK/release/影片/09-动态同机位-升级前后.mp4"
python3 production/delivery/check_twin.py "$WORK"
```

第一遍保存每个渲染时刻的相机变换、视角、近裁剪面和驾驶状态。第二遍保持相同的输入、种子、脚本事件和固定步长，由新游戏独立计算车辆与破损。断言逐帧比较车手、位置、速度、高度、腾空、退赛、比赛时钟和结算时钟。只覆盖相机外参与镜头参数。9 段分别来自演示开场和木船、雪岭与雾林驾驶、五车受控退赛。

视频每个画面上方留 96 像素标识版本，其余为左右各 1920 × 1080 的原始视域。两个画面放在同一个视频帧中，避免播放器独立缓冲引起的漂移。画廊支持拖动、逐帧、半速与片段循环。声音采用新版的游戏内混音，切点约 20 毫秒淡入淡出。核验脚本检查两路相机、时间戳、章节、音频和每段两侧各 5 帧的像素误差。
