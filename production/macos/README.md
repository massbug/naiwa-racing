# 奶家国度

## macOS 安装包

最新正式版可从 [Releases](https://github.com/massbug/naiwa-racing/releases/latest) 下载。安装盘是构建任务生成并通过 Apple 公证的原件。

## 发布新版本

在 [跨平台发布工作流](https://github.com/massbug/naiwa-racing/actions/workflows/macos.yml) 选择 **Run workflow**，分支选择 `main`，填写版本号，例如 `2.1.1`。可选择以下五种模式。

| 模式 | 结果 |
| --- | --- |
| `release` | 并行构建三端，校验 Android 本机签名和 Apple 公证后发布四份安装包及校验清单 |
| `build` | 仅运行 macOS 测试和导出，保存临时签名的 ZIP |
| `verify` | 只读复核指定正式版的标签、公开下载和校验值。在签名构件保留期间还会对比两份 Actions 原件及公证回执 |
| `repair` | 用已核准的同一组导出文件重新制作安装盘并签名公证，仅生成构件，保留原草稿 |
| `resume` | 仅在原构建与签名全部成功、发布步骤失败时，复核原件并发布原草稿 |

也可在当前 `main` 顶端新建并推送形如 `v2.1.0` 的标签。[标签工作流](../../.github/workflows/macos-tag.yml) 验证目标后，在 `main` 上触发同一套发布流程。发布前会再次核对标签指向。两种方式任选其一。普通分支推送和拉取请求不会发布。工作流使用 GitHub 内置令牌创建标签时不会递归触发推送任务，详见 [GitHub 触发规则](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow)。

正式版需要递增的三段式版本号。导出时将版本同时写入两份应用的 `CFBundleShortVersionString` 和 `CFBundleVersion`。首版 v2.0.0 由 [原始工作流](https://github.com/massbug/naiwa-racing/actions/runs/49108488015) 生成，短版本号为 2.0，构建版本为 2.0.0，安装盘在验收后上传到 Release。常规正式版由独立的 `publish` 任务完成上传。

### Android 签名与发布

`release` 模式会在 Android 导出后创建本次运行专用的草稿。维护者从该次运行获取未签名 APK，使用原签名密钥在本机签名，再将正式 APK 上传到该草稿。请先确认运行对应的分支、源码提交和版本号。下例中的 `RUN_ID`、`VERSION`（不含 v）、`BUILD_TOOLS`、`KEYSTORE`、`KEY_ALIAS` 由维护者设置，使用空目录执行，密码在本机提示时输入。

```sh
gh run download "$RUN_ID" -R massbug/naiwa-racing -n "NaiwaRacing-Android-arm64-unsigned-$VERSION"
"$BUILD_TOOLS/zipalign" -P 16 -f 4 NaiwaRacing-Android-arm64-unsigned.apk aligned.apk
"$BUILD_TOOLS/apksigner" sign --ks "$KEYSTORE" --ks-key-alias "$KEY_ALIAS" --v1-signing-enabled false --v4-signing-enabled false --out NaiwaRacing-Android-arm64-release.apk aligned.apk
"$BUILD_TOOLS/apksigner" verify --print-certs NaiwaRacing-Android-arm64-release.apk
gh release upload "v$VERSION" -R massbug/naiwa-racing NaiwaRacing-Android-arm64-release.apk
```

`publish` 核对 Android 正式证书和签名前后每项文件内容、Windows 构建摘要、两个 Mac 包的来源、版本、公证记录和证书。五个附件在 GitHub 上的摘要全部匹配后才发布为 Latest。若签名未及时完成，可在上传后重跑同一次运行的失败任务。已有正式版和其他运行的草稿不会被覆盖。

### 恢复中断的发布

若只有发布脚本需要修复，核对原运行中两个签名任务的安装盘摘要、导出尝试编号、游戏与 Windows 摘要、Android 内容摘要及草稿 APK 摘要，再将这些值和原提交、运行、草稿编号写入 [approved-publication.json](approved-publication.json)。从 `main` 运行 `resume`。它会复核四个安装包、证书、公证回执和草稿归属，沿用原游戏提交作为版本标签。发布页同时链接发布验证和原始签名运行。此模式不重新构建或签名。

### 恢复中断的签名

如果仅有一端临时失败，优先在原运行中重试失败任务。若需要更新打包脚本，先核对原运行的分支、版本和成功的导出步骤。将原提交、运行编号、导出尝试编号、两份 ZIP 和游戏内容的 SHA-256 写入 [approved-export.json](approved-export.json)。在原始导出构件过期前，从 `main` 运行 `repair`。两份安装包都需要重新通过 Apple 公证、票据和挂载检查。回执分别记录原始构建和签名脚本的提交。

恢复时仅使用原运行的草稿，并逐一核对两份回执、Windows 摘要、Android 签名与原始内容。重新生成四个文件的校验清单，核对 GitHub 上的所有附件后再公开。版本标签指向原始游戏提交。发布说明按顺序链接签名运行和原始构建，以便 `verify` 核对两次运行。

### 构建用时

GitHub Actions 分别显示导入、比赛测试和打包用时。三端各自缓存 `.godot/imported`，按引擎、系统、架构、导入设置和资源内容区分。首次构建或导入设置变化时会重新生成缓存。若只有素材改变，Godot 会核对已有资源并重导变化的文件。缓存不含可执行文件、存档或签名材料。

CI 将 20 个比赛场景分到四个独立进程，最终核对每条赛道、每个模式和每位车手的覆盖情况。直接运行 `race/check.gd` 仍执行全部场景。Mac 两种版本逐项比对通过后并行压缩。签名、公证、Gatekeeper 和发布清单校验每次都运行。

## 安装版本

| 名称 | 建议使用环境 | 资源 |
| --- | --- | --- |
| m3 | Apple M3 与 macOS 26 | 随包提供 Metal 4 着色器库 |
| universal | 其他 GPU 或系统版本 | 新构建在 macOS 26 以上的 Apple9 设备上按需加载同一套库。其他设备走本机编译 |

两份应用都含 arm64 和 x86_64 可执行文件。通用包的官方模板记录了 Apple Silicon 对应 macOS 13、Intel 对应 macOS 11 的最低版本。这是模板声明，实机测试在 Apple M3 与 macOS 26.2 上完成。前向渲染仍要求兼容的 Metal 硬件。

v2.0.0 的两份安装盘有相同的 628 个游戏文件。M3 版多带了 150 组共 1,429 个着色器变体，安装盘约大 103 MiB。两版提供相同的画质选项、赛道和音效。

v2.1.0 的 M3 包提供 168 组共 1,694 个 Metal 变体，通用包没有预置库。当前构建在两份应用中保留同一份游戏数据。M3 包从引擎初始化起使用预编译库。通用包把这些变体保存在 PCK 内的独立 ZIP 里，载入页核对 Metal、系统版本和当前 GPU 系列后再挂载，所以引擎早期仍有少量编译。旧系统与其他设备不会加载不兼容的库。两份包都保留原有画质档位。

在 Apple9、macOS 26 或更新版本运行以下命令，可用空白游戏目录对比同一份游戏数据的三种缓存配置。

```sh
production/macos/build "$WORK/export"
python3 -B production/macos/startup.py "$WORK/export" "$WORK/startup"
```

请使用新的输出目录。脚本通过同版 Godot 的 `--embedded --main-pack` 离屏运行正式导出的 PCK。发行可执行文件不支持这个显示模式。每组默认运行三次，轮换顺序，共用系统驱动缓存。使用 1440×810、高画质、TAA 和静音音频驱动，保留首次教学路径。每轮写入 JSON、引擎日志和教学首屏 PNG。汇总见 `summary.json`。其中 `visible_ms` 计到载入页完全消失，`first_3d_ms` 是提交首个 3D 画面的等待时间，`new_scene_groups` 只统计新写入的 Forward+ 场景着色器组。编译管线和设备驱动仍会影响时间。

## 如何核验

从正式发行页下载时，选择一个 DMG 及同页的 `SHA256SUMS.txt`。可运行 `shasum -a 256 文件名.dmg`，将输出与校验文件中相同文件名的条目核对。

从 Actions 下载时，先确认运行关联的仓库和提交。选择名称以 `NaiwaRacing-macOS-` 开头的构件。下载后解压，会得到安装盘、`receipt.json` 和 `SHA256SUMS.txt`。名称以 `export-` 开头的构件只是构建阶段的临时签名中间文件。

在解压出的文件夹内运行下面的命令。通过校验后打开安装盘，将「奶家国度」拖进「应用程序」。

```sh
shasum -a 256 -c SHA256SUMS.txt
codesign --verify --strict --verbose=2 ./*.dmg
xcrun stapler validate ./*.dmg
spctl --assess --type open --context context:primary-signature --verbose=4 ./*.dmg
```

需要独立分发应用时，可以在工程根目录运行以下命令。第一项参数是解压的构件目录，第二项是空的输出目录。`SOURCE_SHA` 为游戏导出对应的完整提交号，应从运行页面独立核对。也可用 `--team` 和 `--fingerprint` 指定预期的团队和签名证书指纹。工具会只读挂载安装盘，比对安装内容、开发者身份、两个架构的时间戳和游戏资源摘要。复制后还会给单独的应用附加公证票据并再次调用 Gatekeeper。

```sh
python3 -B production/macos/inspect_dmg.py "$ARTIFACT" "$DESTINATION" --commit "$SOURCE_SHA"
```

## 维护者构建

本地需要 Godot 4.7.2 官方标准版、匹配的 macOS 模板、Python 3 和 libzstd。从工程根目录运行 `production/macos/build "$PWD/dist/export"`，选一个尚未使用的输出目录。命令会导入项目、执行比赛和声音回归测试、导出通用应用，再由同一导出生成 M3 版。最后逐一核验游戏文件，比较 SHA-256，生成两份临时签名 ZIP 和 `build.json`。只做通用开发包可以使用 `production/tools/mac_build`。

[工作流](../../.github/workflows/macos.yml) 将构建和签名分配到不同的临时 Mac。前者固定编辑器与模板的下载摘要，不接触签名凭据。每个签名任务只接收一个 ZIP，按本次构建输出或已核准的原始摘要验证 ZIP 和包内文件。它校验包布局和原有临时签名，不执行压缩包里的程序。

签名任务使用 `macos-signing` 环境，部署来源限制为 `main` 分支。Apple 凭据只传递给签名步骤。临时钥匙串中导入已锁定指纹的 Apple Developer ID G2 中间证书和团队证书。应用启用强化运行时和可信时间戳，使用单个原生可执行文件，不申请额外权限。安装盘使用指向 `/Applications` 的标准链接，避免在无界面机器上调用 Swift 获取图标。签名后的安装盘提交 Apple 公证，只有状态为 `Accepted` 且票据、挂载检查和 Gatekeeper 验收全部通过才会上传正式构件。

| 配置 | 名称 |
| --- | --- |
| 组织 Actions 密钥 | `APPLE_CERTIFICATE_P12_BASE64`、`APPLE_CERTIFICATE_PASSWORD` |
| App Store Connect 团队 API 密钥 | `APPLE_API_PRIVATE_KEY`、`APPLE_API_KEY_ID`、`APPLE_API_ISSUER_ID` |
| Actions 变量 | `APPLE_TEAM_ID`、`APPLE_SIGNING_IDENTITY`，后者为 40 位 SHA-1 证书指纹 |

凭据采用与 [naiwa-pointer](https://github.com/massbug/naiwa-pointer/blob/main/docs/releasing.md) 相同的格式。更新证书时请同步更新签名指纹。组织密钥授权选中的仓库，环境规则只约束显式使用该环境的任务。请限制仓库写入权限，评审工作流改动，避免让不受信任的代码接触组织凭据。参见 [GitHub 密钥使用说明](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets)、[Apple 公证指南](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) 和 [Godot 在 macOS 上运行导出程序](https://docs.godotengine.org/en/stable/tutorials/export/running_on_macos.html)。

## 复用 M3 着色器库

通用版和 M3 版使用同一份已验证的 Apple9 预编译库。第一次把 XZ 归档转换成 Godot 所需的记录，后续构建先核对原始归档和转换结果的固定 SHA-256，再直接使用转换后的数据。日志中的 `Metal cache hit` 表示本次省去了解压与转码。两版都重新导出游戏数据、签名、校验。通用版仍按设备与系统选择是否加载 Apple9 库。打包过程中无需启动游戏。

本地缓存位于 `.godot/naiwa-shaders/metal`，CI 按预编译库与打包脚本的摘要复用。文件缺失或损坏时从受信任的 XZ 重新转换。若压缩器生成了不同的有效字节，打包会使用当次验证过的转码结果，跳过缓存发布。以下命令使用全新的构建缓存，第二轮保留同一目录。

```sh
work=$(mktemp -d)
export NAIWA_SHADER_CACHE="$work/cache"
time production/macos/build "$work/cold"
time production/macos/build "$work/warm"
diff "$work/cold/build.json" "$work/warm/build.json"
```

转换缓存只跟随固定库，游戏中新添的着色器仍由 Godot 按需编译。变更材质、动态着色器或首启路径时请用上方离屏测试检查新编译的组数，按需重新制作 M3 库。删除转码缓存不会扩充预编译覆盖范围。

## 重新制作 M3 着色器包

按[制作说明](../README.md)在目标设备上记录场景实际使用的变体，并使用 Xcode 的 Metal 工具链生成、验证新的应用。确认不同赛道、镜头和画质档位无错误后，运行下列命令将其中的 GPU 库压缩为可复用的构建素材。

```sh
python3 -B production/macos/metal_profile.py "$M3_APP" --freeze "$NEW_PROFILE"
```

压缩包只含已验证的 Metal 记录，不含游戏存档、用户目录或项目脚本。生成过程逐组验证解压后的字节与实测版本相同。更新归档时同步更新脚本里的 `PROFILE_HASH`、`PREPARED_HASH` 和实测条目数。升级引擎、GPU 或 Metal 目标版本后需重新采集。

安装盘的布局和打包工具改编自 [naiwa-pointer 的 MIT 授权工具](https://github.com/massbug/naiwa-pointer/tree/2ae24324d25fac88c13d7b44e53a10748765e96a/scripts/ci)，授权文本见 [LICENSE.pointer](LICENSE.pointer)。背景图由游戏内五车阵容实拍生成，更新后可在根目录运行 `swift production/macos/installer.swift`。
