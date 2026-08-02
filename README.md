# Quantux for macOS

Quantux 是一个为 Apple Silicon 制作的个人原生 macOS 桌面宠物。它会在桌面与当前应用窗口边缘活动，支持抚摸、拖动、零食、休息、程序生成音效，以及通过 DeepSeek 进行简短的多轮对话。

> 当前仓库处于公开整理阶段。工程目标以作者正在使用的 Apple Silicon Mac、macOS 26 和 Xcode 26 为准；不承诺旧版 macOS、Intel Mac 或其他开发环境兼容性。

## 直接运行

目前请使用 Xcode 26 从源码运行。待签名与公证流程稳定后，预编译版本会放在 GitHub Releases，而不是提交到 Git 历史。

1. 退出任何已经运行的旧版 Quantux。
2. 打开 `Quantux.xcodeproj` 并运行 `Quantux` scheme。
3. 第一次使用窗口落脚功能时，按引导在“系统设置 → 隐私与安全性 → 辅助功能”允许 Quantux。

## 操作

- 单击 Quantux：抚摸
- 双击 Quantux：打开聊天气泡
- 按住拖动：抱起和放下
- 右键：零食、聊天、勿扰、设置和退出
- 菜单栏爪印：打开所有主要功能

Quantux 默认关闭声音；可在设置中开启。勿扰模式会让它安静休息。亲密度只增加，不会因为离开而惩罚或衰减。

## DeepSeek

在“设置 → DeepSeek”中粘贴 API Key，先点“保存并测试”，然后双击 Quantux 开始聊天。Key 存储在 macOS Keychain，不写入项目文件；最近对话和手动固定的记忆存储在本机并可随时清除。

对话实现遵循 DeepSeek 官方的[多轮对话指南](https://api-docs.deepseek.com/zh-cn/guides/multi_round_chat/)和 [Chat Completion API](https://api-docs.deepseek.com/api/create-chat-completion)。由于官方说明 JSON Output 偶尔可能返回空内容，Quantux 使用普通文本回复与可选情绪标签，并兼容旧 JSON，从而避免第二轮对话因格式问题被丢弃。

当消息包含“搜索”“查一下”“最新”“新闻”或对应英文意图时，Quantux 会尝试调用 DeepSeek 的服务端搜索能力，并尽量在回复后附上来源。该能力依赖 DeepSeek 账户与 API 的当前可用性，属于实验功能；普通闲聊不会触发搜索，检索可能产生额外费用。

## 隐私与权限

辅助功能仅用于读取当前应用可见窗口的位置、大小、角色和最小化状态，把窗口边缘作为落脚点。Quantux 不读取窗口标题、屏幕像素或键盘输入。关闭“在窗口上活动”后，无需此权限也可作为普通桌面宠物使用。

API Key 存储在 macOS Keychain。对话、手动固定的记忆和宠物状态保存在本机用户的 Application Support 目录。只有用户主动发送消息时，最近 12 条消息（通常约 6 轮）和固定记忆才会发送给 DeepSeek。详见 [`PRIVACY.md`](PRIVACY.md)。

## 开发与验证

```sh
open Quantux.xcodeproj
swift test --scratch-path /tmp/QuantuxSwiftBuild
xcodebuild -project Quantux.xcodeproj -scheme Quantux -configuration Release \
  -derivedDataPath /tmp/QuantuxReleaseDerived build
```

核心状态与行为测试在 `Tests/QuantuxCoreTests`。动作清单位于 `Resources/AnimationManifest.json`，新增透明动作图集位于 `Resources/Generated`。

当前公开图集是由干净主形象生成的静态占位版本，用于保证工程可构建；各行为的独立动画帧会在后续公开迭代中逐步替换。可使用 `Tools/build_static_public_atlases.py` 重建占位图集。

素材工具使用 Pillow。建议在临时虚拟环境中运行，避免改动系统 Python：

```sh
python3 -m venv /tmp/quantux-art-tools
/tmp/quantux-art-tools/bin/pip install -r Tools/requirements.txt
/tmp/quantux-art-tools/bin/python Tools/validate_sprites.py
```

公开素材的来源与生成记录见 [`docs/ASSET_PROVENANCE.md`](docs/ASSET_PROVENANCE.md)。本仓库不包含私人原型中使用的封面衍生素材。

## 许可证

源码、工具和文档采用宽松的 [MIT License](LICENSE)。公开猫咪概念图及其派生 PNG 图集采用 [CC0 1.0](ASSET_LICENSE.md)，可自由复制、修改和传播。两者均按现状提供且不附带担保；第三方素材来源和适用范围见素材来源记录。
