# Frost

Frost 是一款 macOS 菜单栏应用。**单击应用名**即可切换应用，**悬停 1 秒**即可从旁边的列表中选择具体窗口。

[下载 Frost.dmg](https://github.com/JINHUILYU/Frost/releases/download/v2.2/Frost.dmg) · [查看最新版本](https://github.com/JINHUILYU/Frost/releases/latest) · [English quick start](#english-quick-start)

## 安装与升级

[GitHub Release v2.2](https://github.com/JINHUILYU/Frost/releases/tag/v2.2) 对应应用版本 **0.4.3**。该安装包适用于搭载 Apple 芯片、运行 macOS 13 或更高版本的 Mac。

1. 如果已安装旧版，点按菜单栏中的 Frost 图标，选择「退出 Frost」。
2. 打开 `Frost.dmg`，将 `Frost.app` 拖入「应用程序」。升级时选择「替换」。
3. 从「应用程序」启动 Frost，菜单栏会出现实心圆 **●**。

安装包使用本地证书签名，未经 Apple 公证。macOS 可能会阻止首次打开。可在对应版本的发布说明中核对安装包的 SHA-256 校验值。

## 切换应用和窗口

点按 **●** 展开应用列表。当前应用旁会显示勾选标记。再次点按菜单栏图标、点按面板外部或按 Esc 即可收起列表。

| 操作 | 鼠标 | 键盘（面板展开时） |
| --- | --- | --- |
| 切换应用 | 单击应用名 | 用 ↑ ↓ 选择，按 Return 或空格确认 |
| 展开窗口列表 | 在应用名上悬停 1 秒 | 选中应用后按 → |
| 切换到具体窗口 | 单击窗口标题 | 用 ↑ ↓ 选择，按 Return 或空格确认 |
| 返回应用列表 | 将指针移回应用列表 | 按 ← |
| 打开设置 | 单击「设置…」 | 按 ⌘, |
| 退出 Frost | 单击「退出 Frost」 | 按 ⌘Q |

窗口列表优先在右侧展开，空间不足时改在左侧。选中最小化的窗口时，Frost 会尝试恢复并置前该窗口。

Frost 优先显示窗口标题，也会尝试读取文档名、选中的标签页或窗口描述。若应用没有提供可用名称，列表会显示应用名、窗口类型和编号。第二行会按可用信息显示文件夹、窗口尺寸、位置和最小化状态。

## 窗口访问权限

**只切换应用无需授权。** 如需选择具体窗口，Frost 需要通过 macOS 辅助功能接口读取并操作窗口。系统授予的控制权限范围较广，请在确认信任应用后再授权。

1. 在任一应用名上悬停 1 秒，点按「打开系统权限设置…」。
2. 在「隐私与安全」中找到「辅助功能」。macOS 27 上对应页面为「系统与 App 保护覆盖」。
3. 若列表中没有 Frost，点按「＋」，在「最近请求」中选择 `Frost.app`，或通过「选取 App…」选择 `/Applications/Frost.app`。
4. 按系统提示确认权限并完成身份验证。重新展开 Frost，在有打开窗口的应用上悬停，检查能否看到窗口标题。

从临时签名版升级到 0.4.3 时，macOS 可能要求重新授权。后续构建会检查签名身份的连续性，权限是否保留由 macOS 决定。

## 常见问题

### 找不到正在运行的应用

打开「设置…」，按应用名称或 Bundle ID 搜索，确认已勾选「在列表中显示」。同一 Bundle ID 的多个实例共用此设置。

Frost 会列出访达等常规应用，以及符合条件的菜单栏应用。系统后台进程和没有窗口的内嵌辅助进程通常不会显示。

### 单击应用后没有出现窗口

单击应用名时，Frost 通过 macOS 请求打开应用。是否新建或恢复窗口由目标应用决定。部分菜单栏工具只响应自己的菜单栏图标。若要切换到已有窗口，可悬停后直接选择。

### 已授权，仍显示「没有可访问的窗口」

先确认目标应用有打开的窗口，再用访达的普通窗口交叉检查。有些应用不会通过辅助功能接口提供全部窗口或标题。

## English quick start

Frost is a macOS menu bar switcher for apps and windows. [Download the v2.2 DMG](https://github.com/JINHUILYU/Frost/releases/download/v2.2/Frost.dmg), drag Frost to Applications and launch it from there. Release v2.2 contains app version 0.4.3 for Apple silicon Macs running macOS 13 or later. The app is locally signed and has not been notarized by Apple.

Click **●** and select an app to switch to it. Hover for **one second** or press the right arrow to choose a window. Click the menu bar icon again or press Esc to close the panel. Open **Settings** to show or hide running apps.

Only window selection requires Accessibility access. Choose **Open Privacy Settings…** in the window panel. On macOS 27, look for **System & App Protection Overrides**. Review the permissions before granting access. Switching from an ad hoc build may require fresh authorization.

## 从源码构建

在 macOS 上安装 Xcode 命令行工具后，可在仓库根目录运行逻辑测试。此步骤无需签名证书。

```bash
mkdir -p build/tests
swiftc app-swift/Sources/App/{VisibilityStore,AppCatalog,WindowMenu}.swift tests/visibility_store_test.swift -o build/tests/visibility_store_test
build/tests/visibility_store_test
```

完整打包需要在钥匙串中准备名为 `Frost Local Signing` 的代码签名身份，包含证书和对应私钥。升级时请保留原证书及私钥。同名的新证书具有不同的签名身份。

```bash
bash scripts/package_and_test.sh
```

打包脚本会运行测试，构建并签名应用，生成 [dist/Frost.dmg](dist/Frost.dmg)，最后挂载检查安装包。若 `/Applications/Frost.app` 已使用证书签名，[签名脚本](scripts/sign_app.sh) 会双向校验新旧版本的代码签名要求。身份缺失、重名或不兼容时，打包会中止。

### 源码索引

| 文件 | 职责 |
| --- | --- |
| [main.swift](app-swift/Sources/App/main.swift) | 菜单栏入口、悬停计时、应用激活与设置 |
| [AppCatalog.swift](app-swift/Sources/App/AppCatalog.swift) | 枚举运行中的应用并筛选窗口所属进程 |
| [SwitchPanel.swift](app-swift/Sources/App/SwitchPanel.swift) | 显示应用和窗口列表 |
| [WindowMenu.swift](app-swift/Sources/App/WindowMenu.swift) | 读取窗口信息、恢复和置前窗口 |
| [VisibilityStore.swift](app-swift/Sources/App/VisibilityStore.swift) | 保存应用显示偏好 |
| [visibility_store_test.swift](tests/visibility_store_test.swift) | 测试显示偏好、应用筛选和窗口命名规则 |

## 历史截图

以下截图来自 0.2 版，界面与当前版本有差异。

![旧版菜单栏图标](Figures/Menu%20Bar.png)

![旧版应用列表](Figures/Frost.png)

![旧版设置窗口](Figures/Settings.png)
