# NetFlowBar

在 Mac 菜单栏实时查看下载和上传速度。点击读数，可以查看最近 60 秒的流量曲线，以及当前收发流量最多的三个应用。界面使用中文，支持单行和双行显示。

**macOS 14 及以上 · Apple 芯片和 Intel · Swift、AppKit、SwiftUI**

[下载最新版](https://github.com/laichao2018/NetFlowBar/releases/latest) · [报告问题](https://github.com/laichao2018/NetFlowBar/issues)

## 效果展示

菜单栏默认分两行显示下载和上传速率。点击网速，在弹窗底部勾选“单行显示”即可将两项并排显示。

<p align="center">
  <img src="docs/screenshots/menu-double.png" width="48%" alt="浅色菜单栏，双行显示下载 8.42 MB/s 和上传 1.28 MB/s">
  <img src="docs/screenshots/menu-single.png" width="48%" alt="深色菜单栏，单行显示下载 826 KB/s 和上传 7.26 MB/s">
  <br>
  <img src="docs/screenshots/panel-light.png" width="48%" alt="浅色弹窗，Wi-Fi 下载趋势和活跃应用排行">
  <img src="docs/screenshots/panel-dark.png" width="48%" alt="深色弹窗，以太网上传趋势和活跃应用排行">
</p>

*图中的网速和应用流量为示例数据。*

## 安装

在 [Releases](https://github.com/laichao2018/NetFlowBar/releases) 下载文件名以 `macOS-universal.zip` 结尾的压缩包并解压。

- **手动启动**　把 `NetFlowBar.app` 拖到“应用程序”文件夹，双击打开。网速显示在菜单栏，程序坞中没有图标。
- **登录时自动启动**　先退出正在运行的 NetFlowBar。将 `InstallApp.command` 和应用放在同一个解压目录中，双击脚本。它会把应用安装到 `~/Applications/NetFlowBar.app`，为当前用户配置登录启动并立即运行。请保留这个安装位置。

预编译包使用本地临时签名，未经 Apple 公证。macOS 可能拦截从网络下载的应用或脚本。也可以检查源码后在自己的 Mac 上构建。

如需核对下载内容，把 ZIP 与同名的 `.sha256` 文件放在一个文件夹，在该目录运行以下命令。

```sh
shasum -a 256 -c NetFlowBar-v1.0.0-macOS-universal.zip.sha256
```

## 读懂网速

| 菜单栏 | 含义 |
| --- | --- |
| ↓ 下载 | 每秒从网卡接收的字节数，对应蓝色曲线 |
| ↑ 上传 | 每秒从网卡发出的字节数，对应橙色曲线 |
| — | 等待下一个样本，或尚未连接可用网卡 |

每秒刷新一次。曲线共用纵轴，峰值表示最近 60 秒内的最高单向速率。单位按十进制换算，1 MB/s 等于 8 Mbps。这里显示当前实际传输的流量，包含局域网传输。程序不会主动下载文件来测试带宽。

点开面板约一秒后，活跃应用会按收发速率之和排序。系统可能把经代理或 VPN 转发的流量记在代理进程下。应用和网卡的统计范围与采样时刻有差异，应用列表的合计值可能与菜单栏不同。

## 如何统计

- 使用 SystemConfiguration 筛选已连接的 Wi-Fi 和以太网接口，排除回环、VPN 隧道、虚拟机网桥和无线直连，减少重复计数。
- 通过 `IFMIB_IFDATA` 读取网卡的 64 位计数器。分别计算每张网卡的字节增量，除以实际采样间隔后再求和。对新连接的网卡、计数器回退、休眠唤醒以及读取失败的情况重新记录基准。
- 曲线保存在内存中。仅在面板展开时调用系统的 `nettop` 采集进程统计，逐个进程求差后合并到应用。收起面板时停止采集应用排行。

## 从源码构建

需要 macOS 14 或更新版本及包含 Swift 编译器的 Xcode 命令行工具。项目没有第三方依赖。

```sh
git clone https://github.com/laichao2018/NetFlowBar.git
cd NetFlowBar
./install.command --test
```

| 命令 | 结果 |
| --- | --- |
| `./install.command --test` | 只运行网速与布局测试 |
| `./install.command --package` | 测试并构建通用应用，向 `dist/` 写入 ZIP 和 SHA-256 校验文件，不安装 |
| `./install.command` | 测试并为本机编译，安装应用并启用登录启动 |

## 退出和卸载

点击弹窗右下角的“退出”可以结束本次运行。已设置登录启动的应用会在下次登录时重新运行。

若使用脚本安装，先在终端执行下方命令卸载当前会话中的启动项，再将 `~/Library/LaunchAgents/com.laichao.netflowbar.plist` 和 `~/Applications/NetFlowBar.app` 移到废纸篓。手动安装的版本只需退出并移除应用。

```sh
launchctl bootout "gui/$(id -u)/com.laichao.netflowbar"
```
