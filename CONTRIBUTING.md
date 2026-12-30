# 参与 readx 开发

欢迎提交可复现的问题、改进建议和代码。安全或隐私问题请按[安全说明](SECURITY.md)私下报告。

## 在本机验证

准备一台运行 macOS 14 或更高版本的 Apple 芯片或 Intel Mac，安装 Xcode 或 Xcode Command Line Tools。应用使用 Swift、AppKit 和 WKWebView。

在仓库根目录运行以下命令。

```sh
bash build.sh
bash tests/run.sh
```

打开 `build/readx.app` 即可手动检查。提交前请根据改动选择相关场景。

- 修改**导入与阅读**时，用自制的两章短文测试拖入、切换章节、关键词跳转和重启后的阅读位置。
- 修改**任务同步**时，用虚构标题检查空列表、权限撤销和关闭同步后的侧栏及搜索结果，确认标题未写入本地文件。
- 修改**在线找书**时，检查取消下载和关闭网页后的行为。自动化测试请使用本地样本，不依赖真实登录。

## 提交更改

尽量让一次拉取请求只解决一个问题。说明改动、复现步骤、测试结果和未覆盖的环境。界面截图请先遮去任务名、个人路径及其他私人内容。只提交可公开分发的示例文件。

项目提供可选的 [GitHub Actions 模板](docs/macos.yml.example)。仓库维护者可以在审核后将模板另存为 `.github/workflows/macos.yml`，启用 macOS 构建与测试。模板不会上传安装包。

项目采用 [MIT 许可证](LICENSE)。
