<p align="center"><img width="90" alt="readx 灰色图标" src="docs/icon.png"></p>

<h1 align="center">readx</h1>

<p align="center">在对话界面里读书、搜章节、做书签，阅读进度保存在 Mac 上。</p>
<p align="center"><b>macOS 14+</b>　·　Apple 芯片 / Intel　·　Swift + WebKit　·　<a href="LICENSE">MIT</a></p>
<p align="center"><a href="https://github.com/wenw20927/readx/releases/download/v1.4.1/readx-v1.4.1-macOS-universal.zip"><b>下载 macOS 版</b></a>　·　<a href="https://github.com/wenw20927/readx/releases/tag/v1.4.1">发布说明</a>　·　<a href="#连接自己的-chatgpt">连接 ChatGPT</a></p>

![阅读样书并打开章节目录](docs/reader-pdf.png)

readx 是一款独立的 macOS 阅读器。把 PDF、EPUB 或 Word 文档拖进「新聊天」，正文就会以回答的样式显示。点底部的「＋」打开目录，或在输入框里查找关键词。阅读和搜索可以离线完成。

界面中的模型名称仅作显示，输入不会发送给 AI。「最近」可选同步 ChatGPT 侧栏中可见的标题。readx 与 OpenAI 没有隶属、合作或背书关系。

## 安装

[下载 readx v1.4.1 通用安装包](https://github.com/wenw20927/readx/releases/download/v1.4.1/readx-v1.4.1-macOS-universal.zip)，解压后把 `readx.app` 放进「应用程序」。也可以查看[发布说明和校验值](https://github.com/wenw20927/readx/releases/tag/v1.4.1)，或[从源码构建](#从源码构建)。

当前二进制包采用本地临时签名，未获 Apple 公证。macOS 可能阻止从网络下载的应用首次启动。请先核对来源和校验值，或检查源码后在本机编译。参阅 [Apple 的应用安全说明](https://support.apple.com/zh-cn/102445)。

## 用内置样书试读

1. 点左侧「更多 → 体验样书下载」，任选《雨夜来信》的 PDF 或 EPUB 版本。两份文件均已内置，无需联网或账号。
2. 正文打开后，点底部的「＋」跳到第二章。输入「白色钟楼」，按回车定位原文。
3. 点「新聊天」，把自己的文件拖进「随心输入」。也可按 ⌘O 选择文件。导入的内容在「项目」里，重开会恢复上次阅读位置。

| 导入方式 | 支持范围 |
| --- | --- |
| 拖放或本地选择 | PDF、无 DRM 的文本型 EPUB、DOCX、DOC、RTF、ODT、TXT、Markdown、HTML |
| 链接或粘贴 | 在新聊天粘贴公众号文章链接或正文，按回车确认。需要网站验证时，可选择打开网页后提取 |
| 在线找书 | 在新聊天输入框上方点「在线找书」，核对网站域名，自行登录、搜索。确认文件名和来源后点击「下载并导入」 |

扫描 PDF 使用 macOS 本机文字识别，可能有错字。正文按阅读顺序重新排版，表格、图片、脚注和复杂样式可能丢失。网页下载的 PDF 和 EPUB 最大 300 MB，其他支持的文档最大 60 MB。加密文档和纯图片 EPUB 暂不支持。

<details>
<summary>查看新聊天和本地样书页面</summary>

![新聊天导入入口](docs/home.png)
![内置的两种样书](docs/preview.png)

</details>

## 连接自己的 ChatGPT

首次安装默认关闭。readx 不要求提供 ChatGPT 密码、API 密钥或登录 Cookie。

1. 在自己的 ChatGPT 桌面端，或 Safari、Chrome 的 [ChatGPT 网页](https://chatgpt.com/) 登录。展开左侧栏并让目标任务可见。
2. 在 readx 左侧点「连接我的 ChatGPT」或按 `⌘,` 打开设置。选择与第一步一致的来源，开启「同步我的最近任务」。
3. macOS 提示时，在「系统设置 → 隐私与安全性 → 辅助功能」允许 readx。该权限范围较广，请只授予可信应用。详情见 [Apple 辅助功能权限指南](https://support.apple.com/guide/mac-help/allow-accessibility-apps-to-access-your-mac-mh43185/mac)。
4. 切回 readx 查看「最近」，或在设置里点「刷新」。同步开启后会在启动和切回时刷新，运行中约每 4 秒检查一次。桌面模式启动时可能在后台打开 ChatGPT。

<img src="docs/connect.png" alt="开启同步后，在辅助功能权限未生效时定位当前应用并重新检测" width="760">

**只同步当前窗口侧栏可见的标题。** 它依赖 macOS 提供的可访问界面信息。网页模式只接受能验证为 `https://chatgpt.com` 的活动网页和识别到的对话链接。新旧客户端、语言和侧栏布局会影响可用性。点击标题会切回对应应用，不能保证直接定位到该会话。

- 浏览器显示空列表时，先把 ChatGPT 设为该浏览器当前窗口的活动标签，展开侧栏，再点「刷新」。仍然为空可尝试桌面端。
- 登录另一个账号时，建议先关闭同步，完成切换再开启。切换来源、失去权限或读不到当前列表时，旧标题从界面移除。自动检测有短暂延迟，应用不会验证用户的账号身份。
- 如果开关已开，readx 仍提示未授权，请点「定位当前应用」。在「系统设置 → 隐私与安全性 → 辅助功能」中选中原来的 readx，点「−」移除，再把访达选中的那份 readx 拖进列表并打开开关。切回 readx 会自动检查，也可点「重新检测」。若仍未生效，按 ⌘Q 完全退出后重开这份 readx。
- 共用电脑时请使用不同的 macOS 用户。切换 ChatGPT 账号只会改变任务来源，同一个系统用户下的本地书架和阅读进度仍然共享。

## 从旧版升级

旧正式版和 readx 共用同一份本机书库。退出旧应用后再打开 readx，项目、书签、阅读进度和字号会保留。以前开启过任务同步的用户也会保留开关设置。旧试用版的书库独立，请从原文件重新导入想保留的书。

## 数据与外部网站

- 书架、书签、正文、进度与偏好以本地文件存放在 `~/Library/Application Support/TextDesk/`，没有额外加密。移除项目会删除导入副本和对应进度，原始文件保留。
- 本版只在内存中使用同步到的任务标题，不从本机的 OpenAI Codex 任务数据库或旧标题缓存补全。旧版本留下的 `recents.json` 可能仍在数据目录内，不会被本版加载。
- 在线找书连接第三方入口 `zlib.ch`，可能跳转到其他域名。readx 无法确认第三方网站的运营方。不要在无法确认身份的页面输入凭据。请只导入有权下载的内容。
- 网站使用隔离的临时窗口。导入后会清理临时下载并结束会话，关闭窗口也会结束会话。若站点要求验证或不支持内嵌登录，请用「浏览器打开」，完成后点「导入已下载文件…」。外部浏览器拥有独立的登录状态。
- 公众号导入、外部网页、原应用入口和系统听写可能使用相应网络服务。详见[安全与隐私](SECURITY.md)。

## 快捷键

| 按键 | 功能 |
| --- | --- |
| ⌘N / ⌘O / ⌘I | 新聊天、选择文件、添加项目 |
| ⌘L / ⇧⌘L | 在线找书、右侧目录与书签 |
| ⌘F / ⌘K | 搜索当前正文、搜索项目和最近任务 |
| 空格 / ⇧空格 | 下一页、上一页 |
| Esc | 关闭弹层或清空搜索，再按可在阅读与新聊天之间切换 |
| ⌘＋ / ⌘－ / ⌘0 | 调整字号、恢复默认字号 |
| ⌘, | 设置与任务连接 |

## 从源码构建

在 Mac 上安装 Xcode 或 Xcode Command Line Tools，使用 Swift 5 语言模式。项目使用系统自带的 AppKit、WebKit、PDFKit、Vision 和 zlib。无需安装第三方依赖，也无需注册任何 API。

在仓库根目录运行以下命令。构建结果为 `build/readx.app`，同时包含 arm64 和 x86_64。

```sh
bash build.sh
bash tests/run.sh
```

有图形桌面会话时，还可以运行隔离的窗口测试。测试使用自制样书和虚构任务，不登录外部服务，不改动你的书库。

```sh
bash tests/gui/run.sh
```

[版本记录](CHANGELOG.md) · [贡献指南](CONTRIBUTING.md) · [安全反馈](SECURITY.md) · [MIT 许可证](LICENSE)

项目代码按 MIT 许可发布。第三方名称、商标、网站与用户导入的书籍仍由各自权利人享有相关权利。
