# 奶家国度

## 山路与镜头

## 先跑一圈

在车库按 **V** 看 28 秒实机演示。按 **Esc** 返回后，按 **回车** 发车。默认车手是奶蛙，数字 **5** 可重新选中他。换到「追光挑战」能跑黄昏版。比赛中用 **1 / 2 / 3** 切换追车、贴地、驾驶舱，用 **H** 隐藏仪表。

| 路段 | 驾驶时可以留意 |
| --- | --- |
| 雪岭 0 到 420 米 | 松林边的积雪、跨越公路的橙色吊厢、左侧第一座跳台。冲下坡后，雪带逐渐变成融水和岩壁。 |
| 雪岭 1,250 到 1,500 米 | 第二条索道、远山逆光和瀑布。上跳台时可以看到下方连续的弯道。 |
| 雪岭 1,590 米附近 | 提前靠右进岩廊。拱顶、侧壁灯带和湿地反光标出方向。穿过闸门后继续沿近道下山。 |
| 雾林速降 | 林冠间的斜光、溪谷木桥和局部秋色。大跳时镜头会同时照顾车身和落区，路边旗帜的声音会随相对方位移动。 |

| ![雪岭索道](../ui/routes/pass.jpg) | ![黄昏山口](../ui/routes/alpenglow.jpg) |
| --- | --- |
| ![雾林木桥](../ui/routes/bridge.jpg) | ![夕阳终点](../ui/routes/twilight.jpg) |

## 试听路线

在车库按 **N** 打开音量页，将「背景音乐」调到 0。回到车库，切换车手能听到车架、木板、铁罐、轮辐和水球的受力声。按 **R** 可在音量页恢复全部默认音量。

- 雪岭左侧的近道从 244 米开始。靠近公路的是木板，再向外是积雪和冰。轮胎接地声随材质改变，压进厚雪有一声短促的闷响。
- 雪岭右侧岩廊的入口和出口各有一次气压变化，进入后能听见侧壁的两次短反射。岩廊灯带和路边旗门用各自的坐标驱动掠过声。
- 雾林连续跳台可听出胎噪消退、气流恢复和着地的次序。换到驾驶舱后更容易听清近处的轮轴和衣领。详见[声音制作与检查](../ui/authoring/SOUND.md)。

## 舒适度与存档

- 暂停比赛调节「镜头动效」。手机上进入「驾驶设置」。**竞速**为默认，速度越快视野越宽，氮气与开罐的推背感更明显。**标准**减轻动态视角、倾斜和震动。**平稳**固定驾驶视角的视野，关掉动态侧倾、速度模糊和屏幕速度线，保留转弯跟随与跳跃追踪。
- 画质和镜头动效分别记忆。**G** 切换画质。桌面端高画质和极致画质启用体积雾及辉光。流畅画质侧重分辨率和绘制开销，关掉速度模糊。
- 旧版本的桌面存档仍在同级的 `奶团飞车/rally.cfg`。新版只在自己的 `user://rally.cfg` 缺失时尝试读取旧档。新进度写入新版目录。Android 保持原应用标识 `com.naiwa.racing`。网页存档独立。

## 维护场景

常规开发直接使用仓库内烘焙好的网格、实例、光照材质和路线数据。下列步骤供修改赛道时重建对应资源。运行前按[主制作说明](README.md)配置 Python、Godot 和制作依赖，并从仓库根目录操作。

```sh
export GODOT=/Applications/Godot.app/Contents/MacOS/Godot
export NAIWA_SCANS="$(mktemp -d)"
TABLES="$NAIWA_SCANS" "$GODOT" --headless --path . --script res://production/tools/route_table.gd
python3 -B production/tools/raceprint.py
python3 -B production/tools/lifts.py
python3 -B production/tools/raceway.py
python3 -B landscape/grove/authoring/build.py verify
```

- [lifts.py](tools/lifts.py) 生成两条索道的支架、缆线和吊厢。[lifts.gd](../landscape/lifts.gd) 读取同一条线的支点和垂度，按行进距离更新吊厢。
- [raceway.py](tools/raceway.py) 同时输出近景路标、岩廊导向灯和 `wind.json`。旗帜和风声的触发点来自同一份坐标。更新图案时先运行 [raceprint.py](tools/raceprint.py)。
- 如果调整了跳台、树种或塔位，按[植被制作说明](../landscape/grove/authoring/README.md)重建，随后执行 `python3 -B production/tools/benches.py`。山坡实例索引绑定 `pass.rte`。仅重跑植被验证不会修改这些资源。
- [routes.gd](../ui/authoring/routes.gd) 拍摄六张巡游背景，运行 `ui/authoring/rebuild routes` 即可重建。载入页封面使用 [hero.gd](tools/hero.gd) 的 `MARKS=naiwa` 机位。

## 验证与录像

`production/tools/descent_suite` 覆盖驾驶、镜头投影、两条路线、四种演示光照组合、音效、手柄、触摸和菜单。用 `production/tools/soda_resume` 在独立目录里测试旧存档迁移、续赛和衣帽解锁。用 `production/tools/input_test` 在有图形会话的机器上测试键鼠和暂停设置。性能采集另用 `production/tools/metrics`。

[录像脚本](tools/ridge_capture.gd) 向原游戏输入方向、刹车、氮气和技能，按真实比赛逻辑推进。整圈用 `pass` 或 `trail`。短镜头可选 `sunset`、`cockpit`、`low`。成片按每秒 60 帧输出，不能用录制耗时或视频帧率推算实时性能。

```sh
work="$(mktemp -d)"
mkdir -p "$work/home/Library/Application Support" "$work/home/Library/Logs"
HOME="$work/home" CFFIXED_USER_HOME="$work/home" "$GODOT" --path . \
  --resolution 1920x1080 --write-movie "$work/pass.avi" --fixed-fps 60 \
  --disable-vsync --script "$PWD/production/tools/ridge_capture.gd" -- pass
```

录制纯音效版时，在上方录像命令前加 `NAIWA_FX_ONLY=1`。脚本只将本次录制的音乐音量设为零。录制使用临时配置，玩家音量和配乐文件保持原样。

### 复现 42 秒短片

在同一个空工作目录里按上例录下五个机位。第一行的 `pass` 对应整圈雪岭公路。另四次把文件名和末尾参数同时改为 `trail`、`sunset`、`cockpit` 和 `low`。再录下游戏内的车库演示并运行[剪辑脚本](cinema/ridge.py)，需本地有 FFmpeg 和 ffprobe。

```sh
HOME="$work/home" CFFIXED_USER_HOME="$work/home" TAKES="$work/reel-data" \
  RUN_ID=reel CLEAN=1 LEVEL=1 "$GODOT" --path . --resolution 1920x1080 \
  --write-movie "$work/reel.avi" --fixed-fps 60 --disable-vsync \
  --script "$PWD/production/cinema/drive.gd"
python3 -B production/cinema/ridge.py "$work" "$work/NaiwaRacing-Ridge.mp4"
```

片头合影和林间车手近景来自游戏内的演示镜头。其余画面来自实际车库和测试驾驶。11 段均以原速剪辑，保留对应的游戏声音，切换时做 1/15 秒交叉淡化。如果更改了比赛或演示的时序，先核对跑圈日志中的起跑、起跳与过线帧，再调整 `SHOTS` 入出点。
