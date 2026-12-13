# 奶团飞车 · 下山见

五辆不该下山的车，两个 2.4 公里的下坡赛道。雪岭公路落差 349 米，有六处跳台和右侧岩廊近道。雾林速降落差 655 米，在林中穿过溪谷和木桥，一路有九处起跳点。

![Godot 实机五车阵容](ui/summit.jpg)

## [在线试玩原版网页游戏](https://massbug.github.io/naiwa-racing/)

点「开始比赛」，按住 **W** 加速，**A / D** 转向，数字键 **1–4** 切换视角。首次打开需载入约 26 MiB 的单文件游戏。也可以下载 [原版 HTML](https://raw.githubusercontent.com/massbug/naiwa-racing/main/docs/index.html)，直接用浏览器离线打开。

网页保留最初的 WebGL 画面与操作。新版 Godot 画质、驾驶镜头和音效请在下方的 macOS 版本中体验。两个版本的存档独立。

## 下载 macOS 正式版

[**Apple M3 · macOS 26**](https://github.com/massbug/naiwa-racing/releases/download/v2.0.0/NaiwaRacing-macOS-m3.dmg)　·　[**通用 macOS 版**](https://github.com/massbug/naiwa-racing/releases/download/v2.0.0/NaiwaRacing-macOS-universal.dmg)　·　[版本说明与校验文件](https://github.com/massbug/naiwa-racing/releases/tag/v2.0.0)

选择一份安装盘，双击 DMG 并把「奶团飞车」拖到「应用程序」，复制完成后推出安装盘。用 Spotlight 搜索「奶团飞车」即可打开。M3 版带有预编译的 Metal 着色器。通用版供其他兼容 Metal 的 Mac 使用，首次在本机编译可能较慢。

游戏默认放大到桌面可用区域，保留菜单栏和窗口按钮。按 **F11** 进入全屏，再按一次恢复原窗口。需要固定尺寸时，可运行 `open -n /Applications/奶团飞车.app --args --resolution 1440x810 -- --windowed`。

两份安装盘都由 [GitHub Actions](https://github.com/massbug/naiwa-racing/actions/runs/49108488015) 从 [6a13151](https://github.com/massbug/naiwa-racing/commit/6a13151837f2b11bc5775a5380abadf0d1f57824) 构建，使用 Developer ID 签名并通过 Apple 公证。核验方法见 [macOS 构建说明](production/macos/README.md)。

## 打开 Godot 工程

开发时用 Godot 4.7.2 标准版导入本目录的 [project.godot](project.godot)。首次纹理导入需要一些时间。交付目录的「工程」还提供快速导入包，包含同一套源码与本机完成的纹理、音频等导入数据。按 **F5** 经载入页进入游戏。直接打开 [rally.tscn](rally.tscn) 可以编辑阵容，按 F6 略过载入页。运行时使用 Forward+，在 macOS 上通过 Metal 渲染。游戏离线运行，所有使用中的模型、地形、声音、字体和贴图都已随工程提供。

初始选中奶粉和雪岭公路。按 **回车** 发车，按住 **W** 加速。雪岭从追车视角开始。选车页按 **Q** 或 **E** 换到雾林，车辆起步后进入驾驶舱。单人计时和五车竞速各有两条赛道纪录，和画质、声音设置一起保存在 `user://rally.cfg`。测试脚本使用独立的记录逻辑。

载入页按 **M** 可切换静音。进度条对应车手、材质、环境和两条起始路段的准备进度。进入选车页后音乐连续播放，发车或观看演示时淡出。选车或暂停时按 **N** 打开音量页，可分别调节音乐、车体、轮胎、风噪、环境和碰撞提示。用鼠标拖动，或用上下方向键选项、左右方向键调节。按空格试听，按 **R** 恢复默认，按 **Esc** 返回。只想关掉配乐时将「菜单音乐」调到 0 即可。

### 键盘与界面

| 场合 | 按键 | 动作 |
| --- | --- | --- |
| 选车 | A、D 或左右方向键 | 上一位、下一位 |
| 选车 | 1 / 2 / 3 / 4 / 5 | 豆奶、水球车 / 奶蛋、轮椅 / 奶粉、海盗船 / 奶鼠、铁罐车 / 奶蛙、购物车 |
| 选车 | Q 或 E · T | 切赛道 · 切五车竞速或单人计时 |
| 选车 | 回车或空格 · F1 · V | 发车 · 操作指南 · 约 28 秒的九段游戏内演示 |
| 驾驶 | W、S、A、D 或方向键 | 加速、刹车、左转、右转。刹车配合转向可漂移 |
| 驾驶 | Shift · 空格 · F | 氮气 · 专属主技能 · 奶鼠烟幕或奶蛙套索 |
| 驾驶 | C 或 1–4 | 追车、贴地、驾驶舱、侧前方。按住 R 回望 |
| 驾驶 | Esc 或 P | 暂停或继续，暂停页可返回选车 |
| 比赛或演示 | H | 显示或隐藏界面 |
| 演示 | Esc / 回车 / 空格 / V | 回到选车 |
| 结算 | 回车 · Esc | 再来一局 · 回到选车 |
| 选车或暂停 | N | 调节六项音量，试听并保存 |
| 正常界面 | G · M · F11 | 轮换画质 · 声音开关 · 全屏开关 |

试试奶蛋。沿雪岭公路进入后半段，留意右侧近道提示，在分岔前的 78 米内发动破门冲刺。

## 画质与速度

首次运行默认高画质。已有存档会沿用选择，并迁移旧版的两档设置。HUD 按窗口分辨率绘制。下表列出 16∶9 下三维画面的最高内部尺寸，实际尺寸还受窗口大小约束。

| 预设 | 三维分辨率上限 | 光影与细节 |
| --- | --- | --- |
| 极致画质 | 2560 × 1440 | TAA，四级 4096 阴影，SSAO、SSIL、SSR，体积雾、运动矢量模糊，最高山体和植被细节 |
| 高画质 | 1920 × 1080 | TAA，两级 2048 阴影，SSAO，保留动态天空反射、座舱投影与运动矢量模糊 |
| 流畅画质 | 1280 × 720 | FXAA，两级 2048 阴影，缩短阴影和植被距离，关闭屏幕空间光照与速度模糊 |

高画质下，1440 × 810 和 1920 × 1080 的窗口都以原生分辨率起步。普通比赛的高画质和流畅画质会在持续超出帧预算时分两步降至上限的 91.7% 和 83.7%，负载平稳后逐级回升。比例对宽高同时生效。极致档、选车、演示与 Movie Maker 不触发这套自适应控制。高画质以 60 FPS 为目标，实际帧率与系统负载和视野有关。交付目录的《性能与验收》附带机器、测试条件、长帧和原始数据。

## 工程导览

- [launch.tscn](launch.tscn) 与 [ui/launch.gd](ui/launch.gd) 分批载入资源。[runtime/arrival.gd](runtime/arrival.gd) 在独立线程解压地形和体积数据。两条赛道的植被分区与选车路线分别保留，切换赛道时复用。[runtime/main.gd](runtime/main.gd) 接管场景、输入、视角、存档和表现。编辑器 Grid 只用于预览，比赛站位见 [race/race.gd](race/race.gd) 的 START。内部编号 0–4 依次为奶鼠、奶粉、奶蛙、豆奶、奶蛋。
- [race/](race/) 使用每秒 90 步的街机式赛道坐标模拟。赛道、对手、专属技能和演示时间线各自独立。[landscape/contact.gd](landscape/contact.gd) 将四个轮位投向坡道和桥面，调整外观和悬挂。镜头和损伤部件的运动不会改写排名或赛道坐标。
- [vehicles/](vehicles/) 包括五组原生 Chassis、Dash 和 Salvage 场景。九骨驾驶骨架、眼睑与嘴型、手部握点、惯性姿态、材质污损和分离件由脚本驱动。[Blender 5.1 工坊](production/blender/奶团飞车-车手与载具工坊.blend) 与[导出流程](production/blender/工坊导出工具/README.md) 都在仓库内，另附于交付目录的「建模」。
- [landscape/stage.gd](landscape/stage.gd) 加载两条赛道的网格和实例。远山使用高程网格与分块树线，天空、环境反射和隧道间接光采用 HDR 贴图。路面与林下底色结合扫描材质、接触遮蔽、坡度和湿度。极致档的树冠阴影进入体积雾。部分远景枝叶和林间光束仍使用简化几何。
- [runtime/chase.gd](runtime/chase.gd) 处理弯道预瞄、落点、侧倾和悬挂反馈。[runtime/effects/](runtime/effects/) 在主画面合成之前根据深度与运动矢量处理模糊。切换视角时重置镜头历史。驾驶舱和 HUD 有独立的清晰度保护。
- [runtime/wreckage.gd](runtime/wreckage.gd) 处理五组解体、落地和坐姿。烟火使用预计算体积模拟生成的序列，碎件按初始速度、重力和路面接触运动。车体凹陷与破口由预制资产和材质控制。
- [ui/](ui/) 负责中文界面、技能状态、速度表、分层车体声、地表、风声、林地和隧道混响。[驾驶混音](ui/authoring/SOUND.md) 包含 20 层循环声和 51 个短音，使用 CC0 拟音和原创合成。修改角色动作时请同步对应的触地音效时间。[选车配乐生成脚本](production/cinema/showroom.py) 可重建 64 秒的《山口》。
- [production/](production/README.md) 只存放开发和拍摄工具，由 .gdignore 隔离。修改 [race/track.gd](race/track.gd) 的路线后，还需同步重建 .rte、路面遮罩、植被和设施。制作说明见 [植被](landscape/grove/authoring/README.md) 和 [界面与声音](ui/authoring/README.md)。
- 资源署名和许可见 [地貌与材质](licenses/Materials.txt)、[车辆](vehicles/Materials.txt)、[植被](landscape/grove/CREDITS.txt)、[声音](ui/authoring/SOUND.md)、[字体](ui/OFL.txt) 以及 [引擎许可](licenses/)。请保留许可文件。

## 自检和导出

在工程根目录执行下列命令。最后一步需要 Godot 4.7.2 标准导出模板以及可用的 Metal 图形会话。

```sh
export GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$GODOT" --headless --path . --import
"$GODOT" --headless --path . --script res://race/check.gd
"$GODOT" --headless --path . --script "$PWD/production/tools/suspension_check.gd"
production/tools/mac_build "$HOME/Desktop/奶团飞车.app"
```

自检覆盖五位车手、两种赛制和两条赛道的 20 种组合，以及跳跃与落地、隧道、排名、技能和演示。mac_build 默认输出通用应用。自定义预编译、实机录制、固定机位对照和性能采样方法见 [制作与核验手册](production/README.md)。
