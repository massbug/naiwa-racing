# 《奶团飞车》驾驶声音

## 运行时

`ui/audio.gd` 接收现有的比赛事件和每帧接地数据。播放用的 71 个 PCM 文件由 `ui/sound_bank.gd` 在进入起跑区前预加载。20 个可循环声层和 24 个可复用的瞬态播放器按需发声，不在赛道中打开文件或生成波形。界面提示走干声通道。比赛声场在进入游戏总线前留出 2.05 dB 余量，游戏总线的硬限幅器上限为 −2.4 dBFS。限幅器控制采样峰值，最终交付录音还需复测真峰值。

| 行驶状态 | 声音来源和控制 |
| --- | --- |
| 踩下加速、松开加速 | 车轮负荷、滑行棘轮和五车结构声分开。转速、纵向加速度、制动与加速条分别控制驱动声和泄压。 |
| 追车、低位、驾驶舱、前视 | 追车位保留宽阔的气流声。驾驶舱减弱高频，增加耳侧衣领扑动、低频风压和接近车架的结构声。气流随过弯横移，跟车时减弱迎面风。 |
| 车身 | 铁罐有钢皮弯曲和滚罐声。海盗船使用木板击打、受力吱响与船体共振。购物车的金属网和脚轮各有细碎颤响。水球车能听到液体晃动与橡胶变形。轮椅的辐条和轮毂随轮速振动。每车另有两组受力短音和独立退赛声。 |
| 轮下 | 雪岭 472–512 米、1148–1196 米的路面过渡与着色器一致。森林依据后轮的左右积水深度分配喷溅声像，出水保留短暂湿胎声。木桥使用独立板缝节奏和前后轮过渡声。四轮压缩差、地面反馈和侧滑决定结构声和碎石。 |
| 离地、落地 | 离地抽掉地面与大部分结构声，空中减弱气流。根据相对坡面的下降速度和离地高度迎回风声。落地按冲击强度混合两轴触地、材质、回弹，并短时压低底层。 |
| 超车、路旁、隧道 | 对手和听者在连线上的速度投影控制多普勒音高。预判交会，按侧别和相对速度播放掠过声。林间掠过按距离和路侧间隙采样，不逐棵检测树干。隧道口加入气压变化，隧道内混合 48 / 103 毫秒反射与阻尼混响。 |
| 对战、暂停、退赛 | 短时间内的连续技能保留首击，衰减后续重叠声。暂停淡出赛道瞬态，结算保留退赛和环境尾音。制作脚本的 CONTACT、SETTLE 跟随各车角色落地与坐稳的时序。 |

## 重建与验证

在 Godot 工程根目录执行。重建使用已随源文件提供的本地素材，不需联网。游戏本身不依赖 Python。环境版本见本目录 README.md。

```sh
ui/authoring/rebuild audio
```

脚本先检查 40 个拟音输入的 SHA-256、采样率和长度，再按固定种子执行变速、带通滤波、颗粒重排、模态共振、低频包络和声像处理。输出 32 kHz、16 位 PCM，适配运行时变速和循环。首次生成的片段需要导入两次，第二次应用 `wave_imports.py` 指定的循环与压缩参数。仅验证现有工程时可用以下命令。

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$GODOT" --headless --path . --script "$PWD/ui/authoring/bankcheck.gd"
```

实际有声游戏和 Movie Maker 使用赛事混音。普通无声 Dummy 测试默认关闭播放。用 FFmpeg 检查游戏导出的音轨时，可执行 `ffmpeg -nostats -i capture.wav -af ebur128=peak=true -f null -`。交付宣传片加入配乐后应再测一次。

## 拟音输入及许可

`field/provenance.json` 逐条记录下载 URL、来源集合、原始文件 SHA-256、裁剪位置和制作输入 SHA-256。来源库为 [CC0 Sounds](https://cc0-sounds.exi.software/)，下列输入均按 [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) 公开。输入是拟音素材和声音效果，其中部分已经过原作者处理。没有把它们标为真车实录。保存在 `field/` 的版本经重采样、单声道折叠、去除首尾静音、短淡变和峰值归一化，供本项目再加工。

| 来源集合 | 制作输入 |
| --- | --- |
| rubberduck · [25 CC0 mud SFX](https://opengameart.org/content/25-cc0-mud-sfx) | bog、drag、glob、spatter |
| rubberduck · [100 CC0 SFX](https://opengameart.org/content/100-cc0-sfx) | swell |
| rubberduck · [40 CC0 water / splash / slime SFX](https://opengameart.org/content/40-cc0-water-splash-slime-sfx) | wash、splat、bubble、creek |
| rubberduck · [30 CC0 SFX loops](https://opengameart.org/content/30-cc0-sfx-loops) | hum、water |
| rubberduck · [75 CC0 breaking / falling / hit SFX](https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx) | crack、bar、rock、pebble、grit、slam |
| rubberduck · [100 CC0 metal and wood SFX](https://opengameart.org/content/100-cc0-metal-and-wood-sfx) | snap、rub、twist、plank、knock、jangle、chain、steel、foil、spring、wire、scatter、door |
| Kenney · [Impact Sounds](https://kenney.nl/assets/impact-sounds) | leaf |
| CC0 Sounds · [Micro Pack – Chairmat](https://cc0-sounds.exi.software/collection/micro%20pack%20-%20chairmat/) | drum、bearing、gust |
| CC0 Sounds · [Micro Pack – Small Can](https://cc0-sounds.exi.software/collection/micro%20pack%20-%20small%20can/) | roll、dent、crush |
| CC0 Sounds · [Micro Pack – Organic Wooshes](https://cc0-sounds.exi.software/collection/micro%20pack%20-%20organic%20wooshes/) | veil、cut、rush |

驾驶视角与加减速分层参考 [Forza 官方制作访谈](https://forza.net/news/forza-horizon-5-road-to-mexico-july-update) 中介绍的工作方法。所有风压、滑移、轮轴和车体模态由本项目脚本生成，和上述 CC0 短音分层混制。未采样参考游戏、实机视频或原声音乐。菜单音乐的制作和授权独立于本音效库。


## 菜单、试听与保存

[山口](../../production/cinema/showroom.py) 是本项目为启动与选车制作的 32 小节曲目。运行以下命令可以重建配乐，使用 NumPy、SciPy 与 SoX。请保留 `ui/summit.ogg.import` 内的循环标记。

```sh
python3 production/cinema/showroom.py /tmp/naiwa-lookout.wav
sox /tmp/naiwa-lookout.wav -C 7 ui/summit.ogg
```

[theme.gd](../theme.gd) 在场景切换时保留播放位置，比赛和演示期间停播。[levels.gd](../levels.gd) 把 0–100 的六个数值按平方曲线转换为线性增益。默认值 80 对应原混音，0 对应静音。设置页的预听只经过本游戏的总线。关闭页面时保存到 `user://rally.cfg`，与原有静音开关独立。

环境反射的工作思路另参考 [Dolby 对 Playground Games 音频团队的访谈](https://professional.dolby.com/gaming/gaming-blog/forza-horizon-5/)。游戏中的声场由路段、速度、镜头和赛道坐标驱动，未实现音频光线追踪。
