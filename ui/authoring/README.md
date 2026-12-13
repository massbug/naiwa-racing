# 《奶团飞车》界面和声音源文件

游戏直接读取 ui 下已经导入的字体、头像与声音。此目录只供开发使用，.gdignore 使 Godot 跳过其中的制作工具和字体原件。

## 重建

在工程根目录执行对应命令。脚本会覆盖所选类别的生成文件并调用 Godot 重新导入。默认查找 macOS 应用目录中的 Godot，可用 GODOT 和 PYTHON 环境变量指定其他可执行文件。

```sh
ui/authoring/rebuild fonts
ui/authoring/rebuild icons
ui/authoring/rebuild audio
ui/authoring/rebuild portraits
```

重建全部资源时使用 `ui/authoring/rebuild all`。制作环境使用 Godot 4.7.2 Forward+、Python 3.9.6、fontTools 4.60.2、NumPy 2.0.2 和 SciPy 1.13.1。字体生成只依赖 fontTools，声音生成使用 NumPy 和 SciPy。正常运行游戏无需安装 Python。

## 字体和图标

- raceface.py 从原创二次曲线构建 Apex Display，用于等宽数字计时、速度和里程。徽标的可编辑源文件为 ../crest.svg。
- markings_source.gd 保存 20 个原创图形的路径。emblems.gd 用独立 2D 视口烘焙单色距离场，生成 ../badges.png。运行时 ../markings.gd 按实际界面尺寸和颜色一次绘制每个图标。增加新图形时，保持 NAMES 和 INDEX 的排列一致。
- subsets.py 扫描 ui、runtime 和 race 的 GDScript 文件。原始简体中文字体来自项目提供的 @fontsource/noto-sans-sc 5.3.2。Rally500.ttf 对应 Medium 500，历史文件名 Rally800.ttf 现在对应 Black 900。需要额外字符时补到 extra_glyphs.txt。生成日志中的 missing 一行列出原字体没有的字符。
- 字体原件和中文子集沿用 SIL Open Font License 1.1。授权文本见 fonts/OFL.txt 和 ../OFL.txt。原字体的版权字段为 (c) 2014-2021 Adobe (http://www.adobe.com/), with Reserved Font Name 'Source'. 该字体包随附的许可文件署名为 Google Inc.

## 头像

portraits.gd 在独立 Forward+ 视口中加载五个实际游戏骨架、着色器和雪岭的 HDR，保留驾驶姿势并隔离车身。为使皮肤散射保持启用，分别用黑底和白底渲染，以背景变化提取透明区域，再把两倍采样结果缩为 720 × 600 像素。此步骤需要真实图形后端。若只想检查结果，可指定独立输出目录。

```sh
PORTRAITS="$HOME/Desktop/naiwa-portraits" ui/authoring/rebuild portraits
```

## 声音

- sounddesign.py 使用 40 段 CC0 拟音和固定种子的原创物理合成，离线生成 20 条持续声层和 51 个事件片段。详见 [驾驶声音](SOUND.md) 和 [素材清单](field/provenance.json)。CONTACT 和 SETTLE 两组秒数与车辆退赛动作对齐。
- wave_imports.py 根据 ../sound_bank.gd 的声明更新 WAV 导入参数。bankcheck.gd 验证 32 kHz、16 位 PCM、完整循环边界和一次性事件的播放模式。游戏由 Godot 音频服务器重采样至实际输出设备的采样率。
- ../audio.gd 通过 motion 和 drive 接收车速、路面、积水、视角、悬挂和相邻车位置。瀑布与桥下水流的距离写在 _watercourses 中。移动赛道设施时请同步更新坐标。
- 只有空的 Dummy 音频驱动会跳过播放。Movie Writer 使用完整声音混合。测试录制结束时可先调用 sound.toggle(true)，再让引擎运行几帧以释放正在播放的音频实例。
