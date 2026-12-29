## 奶家国度

### v2.1.1 更新内容

- 新玩家首次进入游戏时会自动开始六步驾驶教学，可随时跳过。已有存档的玩家可在车库选择「新手教学」。
- 手机端加深了摇杆底色，拉开了技能与氮气按钮的间距。
- 修复首次渲染时树冠可能出现蓝色色块的问题。
- Mac、Windows 和 Android 版扩大了着色器预编译覆盖范围。Android 版还会在加载时提前准备终点横幅和护栏，减少教学刚开始时的卡顿。

### 下载与安装

| 平台 | 文件 | 说明 |
| --- | --- | --- |
| Apple M3，macOS 26 | [NaiwaRacing-macOS-m3.dmg](@ASSETS@/NaiwaRacing-macOS-m3.dmg) | 带预编译着色器 |
| 其他兼容 Metal 的 Mac | [NaiwaRacing-macOS-universal.dmg](@ASSETS@/NaiwaRacing-macOS-universal.dmg) | 支持 Apple Silicon 和 Intel，按设备兼容性加载预编译着色器 |
| Windows x86-64 | [NaiwaRacing-Windows-x86_64.zip](@ASSETS@/NaiwaRacing-Windows-x86_64.zip) | 完整解压后运行 `NaiwaRacing.exe`，保留同目录的 PCK 文件 |
| Android ARM64 | [NaiwaRacing-Android-arm64-release.apk](@ASSETS@/NaiwaRacing-Android-arm64-release.apk) | 沿用原正式版签名。旧调试版签名不同，无法直接覆盖，请勿在未备份存档时卸载 |

Mac 用户只需下载一个 DMG。打开后将「奶家国度」拖入「应用程序」，复制完成后推出安装盘。

### 开始驾驶

- 选车页按 **A / D** 换车，**Q / E** 选赛道，**T** 切换赛制，按 **回车** 发车。
- 按住 **W** 加速，**A / D** 转向，**C** 切换视角，**G** 切换极致、高、流畅三档画质。
- 默认使用大窗口，**F11** 切换全屏。**N** 调节六组音量，**M** 静音或恢复。
- 选车页按 **F1** 查看完整操作，按 **V** 观看游戏内演示。

### 签名与完整性

两个安装盘均已使用 Developer ID 签名并通过 Apple 公证。[查看构建和验证记录](https://github.com/massbug/naiwa-racing/actions/runs/@RUN_ID@)。

四份安装包的 SHA-256 可在[校验清单](@ASSETS@/SHA256SUMS.txt)中查阅。
