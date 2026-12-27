# 《奶家国度》驾驶声音

## 这一版的声音从哪里来

制作目录 [mountain](mountain/sources.json) 保存 27 段由 Sound 生成的拟音和单独的鼓组采样及其来源说明。共 611 秒，包含剪辑时留出的无声区。这些声音是生成素材。项目没有录制真车，也没有截取其他游戏、比赛视频或音乐的声音。每条素材在制作时经试听、清理、声道处理和重采样。清单记录内容、时长、声道数和本地制作输入的 SHA-256。

[剪辑表](mountain_audio.py) 使用上述输入。这次重新混合 5 条持续声和 42 个短音，保留车辆、路面与观众的独立声层。另从一条 Sound 录音中剪出发车、喷射、命中、重撞、落地、破风和过线七个重音。当前共有 151 个不同的 WAV，其中 22 条为行驶与环境循环，129 条为短音。71 类短音中，29 类各有 3 个变化版。落地、撞击、掠过、星盖、普通瓶盖、开罐和常用技能分别剪辑。每组的三个声音都播过后才重新抽取，跨组也不会连续重复同一个。轮换使用单独的随机序列，切换效果音不会改变比赛物理或对手决策。

## 运行时

`ui/audio.gd` 接收比赛事件和每帧接地数据。151 个 32 kHz、16 位 PCM 文件由 `ui/sound_bank.gd` 在进入起跑区前预加载，解码后共 22,243,328 字节，约 21.21 MiB。22 条可循环声层和 24 个可复用的瞬态播放器按需发声。界面提示走干声通道。比赛声场在进入游戏总线前留出 4 dB 余量，游戏总线的硬限幅器上限为 −2.4 dBFS。限幅器控制采样峰值，最终视频编码后还需复测真峰值。

| 行驶状态 | 声音来源和控制 |
| --- | --- |
| 踩下加速、松开加速 | 车轮负荷、滑行棘轮和五车结构声分开。转速、纵向加速度、制动与加速条分别控制驱动声和泄压。 |
| 追车、低位、驾驶舱、前视 | 追车位保留宽阔的气流声。驾驶舱减弱高频，增加耳侧衣领扑动、低频风压和接近车架的结构声。气流随过弯横移，跟车时减弱迎面风。 |
| 车身 | 铁罐有钢皮弯曲和滚罐声。海盗船使用木板击打、受力吱响与船体共振。购物车的金属网和脚轮各有细碎颤响。水球车能听到液体晃动与橡胶变形。轮椅的辐条和轮毂随轮速振动。每车另有两组受力短音和独立退赛声。 |
| 轮下 | 雪岭 244–396 米左侧近道按轮下的木板、粉雪、冰面和柏油切换。雪堆有三种短促的冲击声。472–512 米、1148–1196 米的路面过渡与着色器一致。森林依据后轮的左右积水深度分配喷溅声像，出水保留短暂湿胎声。木桥使用独立板缝节奏和前后轮过渡声。四轮压缩差、地面反馈和侧滑决定结构声和碎石。 |
| 离地、落地 | 起跳音量跟随离地速度。二次回弹没有第二次跳台敲击。空中撤去胎噪，减弱结构声和气流。根据相对坡面的下降速度和离地高度迎回风声。落地按材质、悬挂和垂直冲击混音。轻落地比较轻脆，大跳落地的音高偏低，并短时压低环境。 |
| 超车、路旁、隧道 | 对手和听者在连线上的速度投影控制多普勒音高。预判交会，按侧别和相对速度播放掠过声。林间掠过按距离和路侧间隙采样，不逐棵检测树干。隧道口加入气压变化，隧道内混合 48 / 103 毫秒反射与阻尼混响。 |
| 对战、暂停、退赛 | 短时间内的连续技能保留首击，衰减后续重叠声。暂停淡出赛道瞬态，结算保留退赛和环境尾音。制作脚本的 CONTACT、SETTLE 跟随各车角色落地与坐稳的时序。 |

## 汽水派对

普通瓶盖用金属扣件、闭镲和秒表的短音。同组拾取时逐个升调，第三枚稍响。星盖用短划碟衬托金属铃尾，降低音量给空中气流留空间。开罐按拉环、气泡和泄压的次序发声。对手开罐有距离衰减。试改这几组声音可以执行 `python3 -B ui/authoring/mountain_audio.py cap_pick star_pick fizz_open citrus pull_tab prize`，同一组的变化版会一起生成。随后重新导入。

## 持续加速和场边声

- 车轮负荷使用 9.17 秒的轴承和滚动循环，氮气使用 8.61 秒的压缩气流。变速和音量在运行时平滑跟随车速。加速带和尾流冲刺只抬升持续气流。对手加速由车体和掠过声表现，短点火声只留给玩家。
- 一次长按只点火一次。刹车、腾空暂时停止喷射，恢复时沿用原来的点火状态。耗尽后等玩家松开，补气不会自动重启。只有主动松开一次持续超过 0.72 秒的喷射，才有轻微的泄压声。
- 平路不定时插入车架声或路缝声。强压缩、滑移、切入路沿和较深的积水分别触发短音。减少路噪后保留山谷的风、水流和林地的鸟声。
- `mountain/appla.wav` 和 `mountain/finish.wav` 提供场边观众声。五人竞速、双峰杯和追光模式在发车、冲线时分别使用 `applause` 和 `cheer`，随「环境与观众」调节。通过光门的短提示随「碰撞与提示」调节。
- `production/tools/drive_audio_test.gd` 用同一辆海盗船在两条赛道各跑 30 秒的持续油门和持续油门加氮气，计数点火和泄压，检查负荷层连续性。另用五车杯赛检查对手氮气和尾流触发不会叠加点火。用 `production/tools/descent_suite` 一起运行。

## 载具和技能拟音

[foley_edit.py](foley_edit.py) 先对照清单核验输入，再进行带通、时间对齐、变速、动态控制与空间混合。循环层先在各自接缝等功率交叉淡化，再按整周期重采样。单次音效按起音时刻对齐，保留音头，用独立的衰减塑造回弹与散落声。四倍过采样估计峰值，留出约 1.7 dB 的插值余量。车体声源的方向由游戏中的相对位置决定。

| 角色 | 行驶声 | 技能提示 |
| --- | --- | --- |
| 奶鼠 | 铁罐滚动、薄钢片颤响 | 石子离弦时弹响，烟幕单独放气 |
| 奶粉 | 木船受力、空腔低响 | 一轮双炮合成一个片段，带错开的后坐声 |
| 奶蛙 | 购物车脚轮、网篮摇晃 | 开罐一次，四次短促抛掷，套索单独甩响 |
| 豆奶 | 水球内液体晃动 | 短水泡和落地溅水分开，降低连发堆叠 |
| 奶蛋 | 轮毂棘轮 | 冲刺包含机械咬合和加速气流 |

## 重建与验证

从工程根目录执行。常规游戏不需要 Python，制作环境版本见 [README](README.md)。已保存制作输入，重建可以离线进行。

```sh
ui/authoring/rebuild audio
python3 -B ui/authoring/mountain_audio.py --check
production/tools/descent_suite
```

- `rebuild audio` 先输出 WAV 和资源声明。Godot 执行第一次导入后，`wave_imports.py` 指定无损 PCM 及循环参数。再次导入后运行 `bankcheck.gd`，检查声道分组数量、采样率、位深、循环边界、每组 64 次轮换和七首曲目的小节总长与导入设置。
- `--check` 只读重建并逐样本比对基础的 144 个 WAV，另外检查七个重音文件和声明，检查声明、重复波形、静音、单声道折叠、循环接缝、起止样本和四倍过采样峰值。依赖版本见制作说明。
- `drive_audio_test.gd` 检查油门、氮气和尾流，还会检查旗门、岩廊、起跳、回弹、落地、雪堆和近道四种相邻路面。
- 在 [实机录像](../../production/RIDGE.md) 的命令前设置 `NAIWA_FX_ONLY=1` 可单独录音效。Godot Movie Writer 走完整混音。普通无声 Dummy 测试默认关闭播放。可用 `ffmpeg -nostats -i capture.wav -af ebur128=peak=true -f null -` 复查整段和编码后的文件。

## 早期素材与署名存档

制作目录由 `.gdignore` 排除。旧版的 `foley/`、`field/`、`race_foley.py` 和旧合成配方保留作历史记录。当前音效库和重建流程只使用上方的新版输入。旧命令 `sounddesign.py` 默认转到新版剪辑表。仅在单独的工作副本中使用 `--legacy`，它会覆写现用成品。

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

驾驶视角与加减速分层参考 [Forza 官方制作访谈](https://forza.net/news/forza-horizon-5-road-to-mexico-july-update) 中介绍的工作方法。

## 车库、赛道与领奖台

七首器乐曲由 Sound 为本项目生成，共用现场感的切分鼓、贝斯、短句电吉他和唱盘划碟。曲目在循环末端借用下一小节的起音做短交叉淡化。导入时打开整曲循环，起点为零，保留每首的 BPM，beat_count 设为零。

| 场景 | 曲名 | 文件 | BPM | 小节 | 秒 |
| --- | --- | --- | ---: | ---: | ---: |
| 载入与车库 | 板房午后 | [summit.ogg](../summit.ogg) | 99 | 32 | 77.576 |
| 赛事选择与普通领奖 | 反光雪线 | [downhill.ogg](../downhill.ogg) | 140 | 72 | 123.429 |
| 观战 | 林间近道 | [timberline.ogg](../timberline.ogg) | 132 | 64 | 116.364 |
| 雪岭公路 | 红线 | [redline.ogg](../redline.ogg) | 174 | 48 | 66.207 |
| 雾林速降 | 发卡弯 | [switchback.ogg](../switchback.ogg) | 168 | 56 | 80.000 |
| 夺冠与挑战成功 | 金色终点 | [gold.ogg](../gold.ogg) | 112 | 16 | 34.286 |
| 退赛与挑战失败 | 再来一局 | [replay.ogg](../replay.ogg) | 92 | 16 | 41.739 |

选车时鼓边与机械开关一起响。倒计时留出三次干净的敲击，发车用军鼓和吊镲接入比赛第一拍。起跳听板尾弹响，空中超过 0.22 秒后配乐逐渐收掉高频，临近地面重新打开。落地、碰撞、漂移释放和点火只在玩家身上短暂压低音乐，同一时刻取最强的一次。最后一圈剩下 500 米时配乐渐强，全程维持原调和速度。冲线后先听划碟和观众，按比赛结果接入对应曲目。观战切换车手时音乐连续，退出后恢复结算曲。

声音库可以用上方的命令单独重建。七首 Ogg 随游戏保存。若需重新剪辑，在有原始录音的制作机上执行以下命令。输入为 48 kHz 双声道的 `garage.wav`、`ridge.wav`、`cedar.wav`、`redline.wav`、`switchback.wav`、`gold.wav`、`replay.wav` 和七个重音的来源 `punch.wav`，本机制作目录位于未纳入版本管理的 `dist/Backspin/originals`。脚本需要 NumPy、SciPy 和 SoX。旧版《山口》脚本仅供存档。

```sh
python3 -B ui/authoring/mixtape.py dist/Backspin/originals
```

[theme.gd](../theme.gd) 负责场景和比赛状态间的配乐切换。[levels.gd](../levels.gd) 把 0–100 的六个数值按平方曲线转换为线性增益。默认值 80 对应原混音，0 对应静音。设置页的预听只经过本游戏的总线。关闭页面时保存到 `user://rally.cfg`，与原有静音开关独立。

环境反射的工作思路另参考 [Dolby 对 Playground Games 音频团队的访谈](https://professional.dolby.com/gaming/gaming-blog/forza-horizon-5/)。游戏中的声场由路段、速度、镜头和赛道坐标驱动，未实现音频光线追踪。
