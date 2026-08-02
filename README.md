# Macto

一个只保留两项功能的原生 macOS 菜单栏工具：

1. **单击 Dock 图标最小化**：当前前台应用已激活时，再次单击它的 Dock 图标，最小化当前窗口。
2. **关闭窗口即退出**：在设置中添加应用；关闭名单中应用的原生窗口后，退出整个应用。

## 系统要求

- macOS 13 或更高版本
- 辅助功能权限
- 目标应用需提供标准 macOS 辅助功能窗口

## 使用

1. 启动 Macto。
2. 从菜单栏图标打开“设置”。
3. 打开“系统设置 > 隐私与安全性 > 辅助功能”，允许 Macto。
4. 开启 Dock 单击最小化；按需把应用加入“关闭窗口时退出”名单。

设置通过 `UserDefaults` 保存在本机。应用不注入其他进程、不修改系统文件，也不进行网络请求。

## 从源码构建

```sh
swift build
./scripts/build-app.sh
open "build/Macto.app"
```

运行测试：

```sh
swift test
```

## English

Macto is a native macOS menu bar utility containing only two user-facing features:

1. **Dock click to minimize:** click the current frontmost application's Dock icon again to minimize its active window.
2. **Quit on close:** select applications in Settings; closing a native window belonging to a listed app quits that app.

It requires macOS 13 or later and Accessibility permission. Settings remain local in `UserDefaults`; the app performs no network requests, process injection, or system-file modification.

## License

[MIT](LICENSE)
