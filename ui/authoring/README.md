# 《奶家国度》界面和声音源文件

游戏直接读取 ui 下已经导入的字体、头像与声音。此目录只供开发使用，.gdignore 使 Godot 跳过其中的制作工具和字体原件。

## 重建

在工程根目录执行对应命令。脚本会覆盖所选类别的生成文件并调用 Godot 重新导入。默认查找 macOS 应用目录中的 Godot，可用 GODOT 和 PYTHON 环境变量指定其他可执行文件。

```sh
ui/authoring/rebuild fonts
ui/authoring/rebuild icons
ui/authoring/rebuild launcher
ui/authoring/rebuild audio
ui/authoring/rebuild portraits
ui/authoring/rebuild routes
```

重建全部资源时使用 `ui/authoring/rebuild all`。制作环境使用 Godot 4.7.2 Forward+、Python 3.9.6、fontTools 4.60.2、NumPy 2.0.2 和 SciPy 1.13.1。字体生成只依赖 fontTools，声音生成使用 NumPy 和 SciPy。正常运行游戏无需安装 Python。

## 字体和图标

- launcher.gd 从车库使用的 crest.svg 山形标志绘制应用图标。它会重建 mark.svg、1024 像素的 mark.png、320 像素的启动图 boot.png 和 ui/launcher 下三张 432 像素的 Android 图层。更换主图标时应保留前景的安全边距，并检查圆形、圆角和单色图标的显示效果。
- raceface.py 从原创二次曲线构建 Apex Display，用于等宽数字计时、速度和里程。徽标的可编辑源文件为 ../crest.svg。
- 雪线图标的原稿在 [snowline.svg](snowline.svg)。前 36 枚图标按每行四枚排布，单格 80 × 80，图形区 64 × 64。emblems.gd 在末行补入 markings_source.gd 的林道、声音、静音与飞行图标，再生成距离场图集 ../badges.png。修改后运行 `ui/authoring/rebuild icons`，保持图形顺序、COUNT、EXTRAS 和 ../markings.gd 的 INDEX 一致。菜单的等高线与斜边单独保存在 ../snowline_rail.svg。
- subsets.py 扫描 ui、runtime 和 race 的 GDScript 文件。原始简体中文字体来自项目提供的 @fontsource/noto-sans-sc 5.3.2。Rally500.ttf 对应 Medium 500，历史文件名 Rally800.ttf 现在对应 Black 900。需要额外字符时补到 extra_glyphs.txt。生成日志中的 missing 一行列出原字体没有的字符。
- 字体原件和中文子集沿用 SIL Open Font License 1.1。授权文本见 fonts/OFL.txt 和 ../OFL.txt。原字体的版权字段为 (c) 2014-2021 Adobe (http://www.adobe.com/), with Reserved Font Name 'Source'. 该字体包随附的许可文件署名为 Google Inc.

## 赛事背景

routes.gd 用游戏内镜头、赛道和灯光渲染六张 1920 × 1080 实景图，供巡游和接力选站使用。脚本会隐藏车手、拾取物和仪表，按赛道上的米数设置镜头。需要图形后端。设置 `ROUTE_STILLS` 可将试拍输出到独立目录。请保留 ui/routes 下的导入参数，运行时按需读取压缩纹理。

## 头像

portraits.gd 在独立 Forward+ 视口中加载五个实际游戏骨架、着色器和雪岭的 HDR，保留驾驶姿势并隔离车身。为使皮肤散射保持启用，分别用黑底和白底渲染，以背景变化提取透明区域，再把两倍采样结果缩为 720 × 600 像素。此步骤需要真实图形后端。若只想检查结果，可指定独立输出目录。

```sh
PORTRAITS="$HOME/Desktop/naiwa-portraits" ui/authoring/rebuild portraits
```

## 声音

- `mountain_audio.py` 和 `foley_edit.py` 使用 27 段 Sound 拟音和鼓组采样，离线制作 22 条持续声层和 122 个事件片段。详见[驾驶声音](SOUND.md)和[素材清单](mountain/sources.json)。CONTACT 和 SETTLE 两组秒数与车辆退赛动作对齐。
- [mixtape.py](mixtape.py) 独立剪辑车库与两条赛道的三首配乐。`rebuild audio` 重建音效库并检查已导入的配乐，不会覆写配乐。
- wave_imports.py 根据 ../sound_bank.gd 的声明更新 WAV 导入参数。bankcheck.gd 验证 32 kHz、16 位 PCM、完整循环边界和一次性事件的播放模式。游戏由 Godot 音频服务器重采样至实际输出设备的采样率。
- ../audio.gd 通过 motion 和 drive 接收车速、路面、积水、视角、悬挂和相邻车位置。瀑布与桥下水流的距离写在 _watercourses 中。移动赛道设施时请同步更新坐标。
- 只有空的 Dummy 音频驱动会跳过播放。Movie Writer 使用完整声音混合。测试录制结束时可先调用 sound.toggle(true)，再让引擎运行几帧以释放正在播放的音频实例。
