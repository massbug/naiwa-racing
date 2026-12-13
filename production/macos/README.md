# 奶团飞车的 macOS 安装包

已发布的 v2.0.0 可从 [Releases](https://github.com/massbug/naiwa-racing/releases/tag/v2.0.0) 下载。安装盘是构建任务生成并通过 Apple 公证的原件。

## 发布新版本

在 [macOS 工作流](https://github.com/massbug/naiwa-racing/actions/workflows/macos.yml) 选择 **Run workflow**，分支选择 `main`，填写版本号，例如 `2.0.1`。三种模式分开运行。

| 模式 | 结果 |
| --- | --- |
| `release` | 构建、签名、公证并自动发布两份 DMG 和一个 SHA-256 清单，标记为 Latest |
| `build` | 仅运行 Godot 测试和导出，保存临时签名的 ZIP |
| `verify` | 只读复核指定正式版的标签、公开下载和校验值。在签名构件保留期间还会对比两份 Actions 原件及公证回执 |

也可在当前 `main` 顶端新建并推送形如 `v2.0.1` 的标签。[标签工作流](../../.github/workflows/macos-tag.yml) 验证目标后，在 `main` 上触发同一套发布流程。发布前会再次核对标签指向。两种方式任选其一。普通分支推送和拉取请求不会发布。工作流使用 GitHub 内置令牌创建标签时不会递归触发推送任务，详见 [GitHub 触发规则](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow)。

正式版需要递增的三段式版本号。导出时将版本同时写入两份应用的 `CFBundleShortVersionString` 和 `CFBundleVersion`。首版 v2.0.0 由 [原始工作流](https://github.com/massbug/naiwa-racing/actions/runs/49108488015) 生成，短版本号为 2.0，构建版本为 2.0.0，安装盘在验收后上传到 Release。后续正式版由独立的 `publish` 任务完成上传。

只有 `publish` 任务能写入 Release，任务不接收 Apple 私钥。它只从本次运行读取两种已签名构件，核对来源、版本、游戏内容摘要、公证记录和证书指纹，再创建草稿。只有三个附件在 GitHub 上的摘要全部匹配才公开草稿。上传中断后可重跑同一次运行中失败的任务，已核对的附件会复用。已有正式版和其他运行的草稿不会被覆盖。

## 安装版本

| 名称 | 建议使用环境 | 资源 |
| --- | --- | --- |
| m3 | Apple M3 与 macOS 26 | 随包提供 Metal 4 着色器库 |
| universal | 其他 GPU 或系统版本 | 在本机生成着色器缓存，第一次打开需要更长时间 |

两份应用都含 arm64 和 x86_64 可执行文件。通用包的官方模板记录了 Apple Silicon 对应 macOS 13、Intel 对应 macOS 11 的最低版本。这是模板声明，实机测试在 Apple M3 与 macOS 26.2 上完成。前向渲染仍要求兼容的 Metal 硬件。

v2.0.0 的两份安装盘有相同的 628 个游戏文件。M3 版多带了 150 组共 1,429 个着色器变体，安装盘约大 103 MiB。两版提供相同的画质选项、赛道和音效。

## 如何核验

从正式发行页下载时，选择一个 DMG 及同页的 `SHA256SUMS.txt`。可运行 `shasum -a 256 文件名.dmg`，将输出与校验文件中相同文件名的条目核对。

从 Actions 下载时，先确认运行关联的仓库和提交。选择名称以 `NaiwaRacing-macOS-` 开头的构件。下载后解压，会得到安装盘、`receipt.json` 和 `SHA256SUMS.txt`。名称以 `export-` 开头的构件只是构建阶段的临时签名中间文件。

在解压出的文件夹内运行下面的命令。通过校验后打开安装盘，将「奶团飞车」拖进「应用程序」。

```sh
shasum -a 256 -c SHA256SUMS.txt
codesign --verify --strict --verbose=2 ./*.dmg
xcrun stapler validate ./*.dmg
spctl --assess --type open --context context:primary-signature --verbose=4 ./*.dmg
```

需要独立分发应用时，可以在工程根目录运行以下命令。第一项参数是解压的构件目录，第二项是空的输出目录。`SOURCE_SHA` 为签名运行对应的完整提交号，应从运行页面独立核对。也可用 `--team` 和 `--fingerprint` 指定预期的团队和签名证书指纹。工具会只读挂载安装盘，比对安装内容、开发者身份、两个架构的时间戳和游戏资源摘要。复制后还会给单独的应用附加公证票据并再次调用 Gatekeeper。

```sh
python3 -B production/macos/inspect_dmg.py "$ARTIFACT" "$DESTINATION" --commit "$SOURCE_SHA"
```

## 维护者构建

本地需要 Godot 4.7.2 官方标准版、匹配的 macOS 模板、Python 3 和 libzstd。从工程根目录运行 `production/macos/build "$PWD/dist/export"`，选一个尚未使用的输出目录。命令会导入项目、执行比赛和声音回归测试、导出通用应用，再由同一导出生成 M3 版。最后逐一核验游戏文件，比较 SHA-256，生成两份临时签名 ZIP 和 `build.json`。只做通用开发包可以使用 `production/tools/mac_build`。

[工作流](../../.github/workflows/macos.yml) 将构建和签名分配到不同的临时 Mac。前者固定编辑器与模板的下载摘要，不接触签名凭据。每个签名任务只接收同一次构建的一个 ZIP，以构建任务的输出为准验证 ZIP 和包内文件。它校验包布局和原有临时签名，不执行压缩包里的程序。

签名任务使用 `macos-signing` 环境，部署来源限制为 `main` 分支。Apple 凭据只传递给签名步骤。临时钥匙串中导入已锁定指纹的 Apple Developer ID G2 中间证书和团队证书。应用启用强化运行时和可信时间戳，使用单个原生可执行文件，不申请额外权限。签名后的安装盘提交 Apple 公证，只有状态为 `Accepted` 且票据、挂载检查和 Gatekeeper 验收全部通过才会上传正式构件。

| 配置 | 名称 |
| --- | --- |
| 组织 Actions 密钥 | `APPLE_CERTIFICATE_P12_BASE64`、`APPLE_CERTIFICATE_PASSWORD` |
| App Store Connect 团队 API 密钥 | `APPLE_API_PRIVATE_KEY`、`APPLE_API_KEY_ID`、`APPLE_API_ISSUER_ID` |
| Actions 变量 | `APPLE_TEAM_ID`、`APPLE_SIGNING_IDENTITY`，后者为 40 位 SHA-1 证书指纹 |

凭据采用与 [naiwa-pointer](https://github.com/massbug/naiwa-pointer/blob/main/docs/releasing.md) 相同的格式。更新证书时请同步更新签名指纹。组织密钥授权选中的仓库，环境规则只约束显式使用该环境的任务。请限制仓库写入权限，评审工作流改动，避免让不受信任的代码接触组织凭据。参见 [GitHub 密钥使用说明](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets)、[Apple 公证指南](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) 和 [Godot 在 macOS 上运行导出程序](https://docs.godotengine.org/en/stable/tutorials/export/running_on_macos.html)。

## 重新制作 M3 着色器包

按[制作说明](../README.md)在目标设备上记录场景实际使用的变体，并使用 Xcode 的 Metal 工具链生成、验证新的应用。确认不同赛道、镜头和画质档位无错误后，运行下列命令将其中的 GPU 库压缩为可复用的构建素材。

```sh
python3 -B production/macos/metal_profile.py "$M3_APP" --freeze "$NEW_PROFILE"
```

压缩包只含已验证的 Metal 记录，不含游戏存档、用户目录或项目脚本。生成过程逐组验证解压后的字节与实测版本相同。更新归档时同步更新脚本里的摘要和实测条目数。升级引擎、GPU 或 Metal 目标版本后需重新采集。

安装盘的布局和打包工具改编自 [naiwa-pointer 的 MIT 授权工具](https://github.com/massbug/naiwa-pointer/tree/2ae24324d25fac88c13d7b44e53a10748765e96a/scripts/ci)，授权文本见 [LICENSE.pointer](LICENSE.pointer)。背景图由游戏内五车阵容实拍生成，更新后可在根目录运行 `swift production/macos/installer.swift`。
