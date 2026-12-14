# Hy-translator · iPad 试用版

为 iPad Air 5 和 iPadOS 26.5 设计。项目最低系统版本为 iPadOS 18，采用 SwiftUI、PDFKit、Apple Translation 和 AVSpeechSynthesizer。文献、书签、词汇及笔记保存在 iPad 本机。无需连接 Mac，也无需配置服务器。

## 在 iPad 上运行

1. 在 iPad 安装或更新 Apple 的 [Swift Playground](https://apps.apple.com/app/id908519492)。
2. 用隔空投送或 iCloud 云盘把 ZIP 传到 iPad。在“文件”中轻点 ZIP 解压。
3. 在 Swift Playground 的“浏览”中点开整个 Hy-translator.swiftpm 项目，点击顶部的运行按钮 ▶︎。如果“文件”中直接打开了文件夹，请从 Swift Playground 的“浏览”入口重新选择整个项目。
4. 进入“使用说明与设备自检”，点击“测试本机英译简中”。第一次按系统提示下载英语和简体中文语言包。也可在 iPad 的“翻译”App 语言列表中预先下载这两种语言。
5. 点扬声器试听美式英语。如需更好的发音，可在“设置”的辅助功能中找到语音设置，下载英语（美国）的增强语音。应用会优先选用本机已有的增强音色。
6. 下载完成后开启飞行模式，重新运行并试译另一句英文。建议用“试读两页示例”，长按第一句英文再调整两端手柄，检查是否出现译文。点右上角的对话气泡图标也可手动输入。

这是可从 Swift Playground 运行的 App 项目。每次使用请打开同一份项目并点运行。当前没有签名 IPA 或 TestFlight 安装链接。不要删除项目或清理其应用数据来升级，重要笔记请另存副本。

## 阅读操作

- 左上角打开目录、书签、笔记和词汇。横屏宽度足够时侧栏常驻，竖屏时点击展开。
- 点书架图标或文件名切换文献。导入 PDF 或 UTF-8 Markdown / TXT 后，应用保存本地副本。重复导入同一内容可沿用记录。
- 长按英文自动调出翻译卡。点击扬声器朗读英文，点击高亮、下划线或星标可添加或取消标记。点击“笔记”输入并保存。
- 点虚线矩形图标，再用手指或 Apple Pencil 拖出区域并写笔记。框选限定在单个 PDF 页面，图片和扫描页支持框选，不含 OCR。
- 点放大镜或外接键盘 ⌘F 查找文字。PDF 搜索逐页匹配，支持上下条跳转。PDF 目录来自文件内嵌大纲。简版 Markdown 按标题和正文显示，不加载外部资源。
- 本机翻译使用 Apple 英语至简体中文语言包，朗读使用系统 en-US 语音。专业术语的译法及声音与 Mac 版 Hy-MT2 / Kokoro 会有差异。此版不含桌面终端，也不会自动同步 Mac 上的资料和笔记。

## 验证范围

2026-12-14 在 Apple Silicon、macOS 15.6.1、Swift 6.1.2 上验证。Reader 的 Catalyst 兼容构建和原生 macOS 翻译接口类型检查通过。测试执行了 PDF 与 Markdown 导入、选区、页码、搜索、目录、书签、笔记与定位、数据重载、朗读文本过滤等检查。对 1180 × 820 和 820 × 1180 两种布局进行了渲染检查。预览译文是排版测试样例。

未连接 iPad Air 5。本机缺少 Xcode 的 iOS SDK 和模拟器，AppleProductTypes 清单仅做了语法解析。Catalyst 不提供 Apple Translation，Mac 的语言对查询返回 supported，未安装英译简中语言包。尚未实测 iPadOS 26.5 上的项目编译、语言包下载与真实离线翻译、触控及扬声器输出。首次在 iPad 打开时请按上方步骤运行设备自检。

在源码仓库的根目录可运行以下命令复查兼容性。测试文件位于项目包之外，不会打包进 iPad 版。

```sh
iPad/Tests/check.sh "$PWD/work/ipad-test"
```
