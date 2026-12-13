## 奶团飞车 · 下山见

在雪岭公路和雾林速降的两条 2.4 公里赛道上，开着海盗船、轮椅、购物车、铁罐或水球车冲线。支持五人竞速、单人计时、四种视角和游戏内电影演示。

### 下载与安装

| 你的 Mac | 在下方 Assets 里下载 |
| --- | --- |
| Apple M3，macOS 26 | **NaiwaRacing-macOS-m3.dmg**，附带预编译的 Metal 着色器，首次启动更快 |
| 其他符合 Metal 要求的 Mac | **NaiwaRacing-macOS-universal.dmg**，首次启动需要在本机编译着色器，请耐心等待 |

两版均含 Apple Silicon 与 Intel 可执行文件，游戏内容相同。实机验证环境为 Apple M3、macOS 26.2。

1. 只需下载一个 DMG，双击打开。
2. 把「奶团飞车」拖进「应用程序」，等复制完成后推出安装盘。
3. 从「应用程序」或 Spotlight 打开「奶团飞车」。首次打开时如出现 macOS 下载确认框，确认应用来源后选择「打开」。

### 开始驾驶

- 选车页按 **A / D** 换车，**Q / E** 选赛道，**T** 切换赛制，按 **回车** 发车。
- 按住 **W** 加速，**A / D** 转向，**C** 切换视角，**G** 切换极致、高、流畅三档画质。
- 默认使用大窗口，**F11** 切换全屏。**N** 调节六组音量，**M** 静音或恢复。
- 选车页按 **F1** 查看完整操作，按 **V** 观看游戏内演示。

### 签名与完整性

两个安装盘均已使用 Developer ID 签名并通过 Apple 公证。[查看构建和验证记录](https://github.com/massbug/naiwa-racing/actions/runs/@RUN_ID@)。

如需核验下载文件，将 **SHA256SUMS.txt** 和所选 DMG 保存在同一目录，在该目录的终端中运行以下命令。通用版请把文件名换成 `NaiwaRacing-macOS-universal.dmg`。

```sh
shasum -a 256 NaiwaRacing-macOS-m3.dmg
```

将结果与校验文件中同名文件对应的 SHA-256 值比较。
