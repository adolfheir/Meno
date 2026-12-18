# Meno

Meno 是一个支持 macOS 和 iPhone 的提醒应用。macOS 版常驻菜单栏，提供系统通知和全屏提醒，iPhone 版使用系统通知。两端共用提醒规则，连接私有同步服务后自动交换提醒和处理记录。

默认使用与全屏提醒相近的中性烟灰背景、浅色文字和原生液态玻璃，仍可在设置中选择明亮或跟随系统。窗口有独立背景，不会透出其他应用的文字。

## 构建与运行

运行需要 macOS 14+；构建需要 Xcode 26+（包含 macOS 26 SDK）及命令行工具，首次构建需下载锁定的 SwiftPM 依赖。macOS 26+ 使用原生液态玻璃；旧系统及开启“降低透明度”时提供清晰的回退界面。

```sh
scripts/test.sh
scripts/build.sh                    # Release，默认本地 ad-hoc 签名
open dist/Meno.app
# 可选：安装到当前用户的 Applications，保留既有安装的副本
scripts/install.sh
```

完整工程验证还包括真实协议和进程集成测试，使用独立测试 App 标识与临时数据，不修改日常 Meno 数据：

```sh
python3.12 -m venv .venv
.venv/bin/python -m pip install --require-hashes -r scripts/requirements-mcp.lock.txt
make integration
make verify
```

GitHub Actions 在 Apple Silicon 与 Intel 上执行检查、测试、Release 打包和隔离集成测试，输出日志、ZIP 与 SHA256SUMS。常用入口见 [开发约定](CONTRIBUTING.md)，安装恢复、分发与手工验收见 [发布与维护](docs/发布与维护.md)。CI 安装包为本地开发签名，未进行分发公证。

如需本机开发证书签名，执行 `MENO_SIGN_IDENTITY='<签名证书名称或 SHA-1>' scripts/build.sh`。构建输出包括 `dist/Meno.app`、`dist/Meno.zip` 和依赖、源文件摘要、签名信息所在的 `dist/build-info.json`。更换正在运行的构建前先执行 `dist/Meno.app/Contents/Helpers/meno quit`，正常退出会取消待触发任务并保存启用偏好。

首次启动只出现菜单栏图标，点击图标中的「到点提醒」打开独立窗口，右侧开关只控制后台。快速创建输入内容、点选时间、选择提醒类型后按回车；展开区域提供精确时间、重复和备注，列表支持编辑、暂停、取消及历史。默认全局快捷键是 **⌃⌥⇧M**，设置中可以更改或关闭，注册冲突时会提示。系统通知需要在设置页主动请求授权，全屏提醒不依赖此权限。

macOS 菜单栏中的「PR 审查」由内置 Review Hub 插件提供。点击名称在默认浏览器打开本地看板；点击「启动后台」可单独拉起已配置的 Review Hub，服务已在线时会复用当前进程。

## 跨设备同步

带部署配置的安装包打开后自动连接预设的同步服务，同步新增、编辑、暂停、取消、确认和延后。两端的本地 SQLite 在断网时仍可读写。独立修改的字段会合并，同字段冲突按逻辑版本和设备标识确定结果。取消状态永久保留，另一端确认过的提醒会撤销相应的待提醒记录。

iPhone 打开应用时自动同步，后台由 iOS 安排刷新。已经安排到 iPhone 的系统通知可以离线触发，后台期间的新提醒要在设备收到数据后才能安排。

应用从仓库根目录的私有 `MenoSync.json` 打包部署配置。服务地址和访问凭据保存在私有配置中。含部署配置的安装包以及服务端 SQLite 仅供个人使用。生成 iOS 工程需要 XcodeGen：

```sh
scripts/generate-ios.sh
open apps/MenoIOS/MenoIOS.xcodeproj
```

iOS 17+。真机运行需在 Xcode 选择自己的开发签名。可在两端设置的「跨设备同步」里查看最近同步或暂停同步。

服务端使用 Python 3 和 SQLite，部署单元在 `services/sync/deploy/`。systemd 服务名为 `meno-sync.service`，数据位于 `/var/lib/meno-sync/meno.sqlite`。公网监听要求 TLS 和安装包凭据，服务证书由 `meno-sync-certificate.timer` 定期检查并在临近过期时续签。开发期间可运行 `python3 services/sync/server.py`，把开发安装包的 `MenoSync.json` 设为 `{"endpoint":"http://localhost:8765"}`，使用本机隔离环境。

## 外部接入

主界面右上角与设置页均可「复制 AI 连接提示词」，直接贴给支持本机终端或 MCP 的 AI。提示词包含当前安装位置、只读连接验证命令及 MCP 配置，复制本身不会创建事项或改变后台状态。

标准 MCP 使用官方 [MCP Swift SDK](https://github.com/modelcontextprotocol/swift-sdk/tree/0.12.1)，版本精确锁定为 0.12.1，随 App 提供 stdio 辅助程序 `Contents/Helpers/meno-mcp`；CLI 为 `Contents/Helpers/meno`。两者通过仅限当前用户的 Unix socket 调用唯一宿主，客户端退出不影响已启用的提醒。

```sh
dist/Meno.app/Contents/Helpers/meno reminders add --title '喝水' --in 20m --type fullscreen --enable-plugin --json
dist/Meno.app/Contents/Helpers/meno apps status reminders --json
```

完整配置、参数、回执和重试规则见 [MCP 与 CLI 接入](docs/MCP与CLI.md)，模块边界、数据迁移和恢复策略见 [开发说明](docs/开发说明.md)，真实运行证据及未覆盖环境见 [首版验收](docs/验收结果.md)。交接和设计原文保留在 `docs/`。

## 灵活的提醒时间

自选时间支持单次、延迟、每天、工作日、自选星期、每月日期或第几个星期几、每年及固定时长间隔；可配置多个时点、间隔周期、固定时区、开始/结束和排除日期。周末可直接选择周六日，也可选择周五六日。界面、CLI 与 MCP 使用同一套规则；例如 `meno reminders add --title '周末提醒' --weekly 5,6,7 --times 10:55,17:55 --timezone Asia/Shanghai --request-id unique-id`。完整格式和月末、闰日、夏令时语义见 [MCP 与 CLI 接入](docs/MCP与CLI.md)。
