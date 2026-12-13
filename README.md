<h1 align="center">
  <img src="docs/images/desktop-opening.svg" width="100%" alt="BiliBili Desktop">
</h1>

<p align="center">
  <strong>BiliBili Desktop</strong> 是一款适用于 Windows 10 / 11 的第三方哔哩哔哩客户端。<br>
  在电脑上追番、看直播、刷动态，还能凭一句弹幕找回名场面。
</p>

<p align="center">
  <a href="https://github.com/ZhaoZan010903/BiliBili-Windows/releases/download/v1.4.0/BiliBili-Desktop-Setup-1.4.0-x64.exe"><img src="docs/images/download-windows.svg" width="226" alt="下载 BiliBili Desktop v1.4.0，Windows x64"></a>
</p>

<p align="center">
  <a href="https://github.com/ZhaoZan010903/BiliBili-Windows/releases/tag/v1.4.0">v1.4.0 更新</a> · <a href="#安装与升级">安装与升级</a> · <a href="#快捷键">快捷键</a> · <a href="https://github.com/ZhaoZan010903/BiliBili-Windows/issues">反馈</a>
</p>

## 「海边那段，求个空降！」

**P3，02:33。** 右键点击视频，选「复制空降链接」，分 P 和时间都会保留。朋友在首页按 <kbd>Ctrl+K</kbd>，粘贴链接后按回车，就能看到列车开到海边的那一刻。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/seaside-player-dark.png">
  <img src="docs/images/seaside-player.png" width="100%" alt="播放器右侧的弹幕列表高亮了 02:33 的「空降成功」，左边是列车驶过海边的画面">
</picture>

<sub>v1.4.0 播放页示例，画面、弹幕和互动数据均为演示内容。</sub>

忘了时间，只记得有人说「这一帧可以做壁纸了」？在右侧的**弹幕列表**搜「壁纸」，点那条弹幕就能跳回去。用 <kbd>,</kbd> 和 <kbd>.</kbd> 逐帧挑好画面，再按 <kbd>S</kbd> 存成 PNG。

## 这次，换你当课代表

- **标个时间**　写评论或回复时，点输入框旁的时钟插入当前播放时间。别人点 `02:33` 就能空降。
- **回到原楼**　在「回复我的」「@ 我的」「收到的赞」里，点通知上的「定位评论」，就能看到高亮的那条评论和楼中楼的上下文。
- **分享神评**　点视频评论下方的发表时间，复制的就是这条评论的链接。粘贴到首页搜索框就能直达。

## 弹幕开着，字幕也要看清

在「弹幕设置」里打开**防挡字幕**，给画面底部留出位置。推荐字体用的是 Noto Sans SC，也可以换成微软雅黑或黑体。调整字号、字重和描边时，预览会跟着变。

长视频的弹幕会跟着播放进度分段加载。右侧列表能搜索已加载的弹幕，也能定位到当前时间。碰到剧透，可以加屏蔽词，或单独屏蔽发送者。

## 在电脑上看 B 站

- **刷首页**　滚过头了，滚轮往回拨，列表马上换向。右键点封面就能加入「稍后再看」。刷短视频时，用滚轮翻页，长按倍速，双击点赞。
- **跟着教程做**　把小窗置顶，用 A-B 循环反复看同一段。练听力时，还能开双语字幕对照。
- **睡前只追一集**　在「播放设置」里选「播完暂停」。也可以设定 15、30、60 或 90 分钟后暂停。
- **蹲直播**　实时看弹幕、礼物和醒目留言。画面卡顿时可以手动切换线路，直播也能定时暂停。

播放器支持切换画质和音轨，可用选项与字幕取决于片源和账号权限。

**高刷屏也用得上。** 界面动效跟随显示器刷新率，视频按片源帧率播放。在「我的 → 应用设置」里可以查看刷新率、调整字号、切换深浅配色，也可以关闭平滑滚动或开启「减少动态效果」。

[165 Hz 滚动实测](docs/v1.3.md#实测) · [浅色](docs/images/settings-v1.4.png) · [深色](docs/images/settings-dark-v1.4.png) · [小窗口与大字号](docs/images/settings-compact-v1.4.png)

## 快捷键

在播放器里按 <kbd>?</kbd> 查看快捷键。想给 UP 主一键三连，长按 <kbd>Q</kbd>。

| 用&NoBreak;途 | 快捷键 |
| :--- | :--- |
| 搜索 | 首页按 `Ctrl+K`，可输入 BV 号，或粘贴视频、番剧、评论链接和 `b23.tv` 短链接 |
| 播放 | `Space` 播放或暂停，`←` / `→` 快退或快进 5 秒，长按 `→` 临时倍速 |
| 跳转 | `[` / `]` 上一 P 或下一 P，`0` 到 `9` 跳到 0% 至 90% |
| 画面 | `F` 全屏，`W` 网页全屏，`T` 宽屏 |
| 声音 | `↑` / `↓` 增减音量，`M` 静音 |
| 文字 | `D` 开关弹幕，`C` 开关字幕 |
| 截图 | `,` / `.` 上一帧或下一帧，`S` 保存截图并复制文件路径 |

## 安装与升级

1. 下载 [Windows x64 安装包](https://github.com/ZhaoZan010903/BiliBili-Windows/releases/download/v1.4.0/BiliBili-Desktop-Setup-1.4.0-x64.exe) 和 [SHA-256 校验文件](https://github.com/ZhaoZan010903/BiliBili-Windows/releases/download/v1.4.0/BiliBili-Desktop-Setup-1.4.0-x64.exe.sha256)。其他版本见 [Releases](https://github.com/ZhaoZan010903/BiliBili-Windows/releases)。
2. 安装包未签名。在下载目录打开 PowerShell，运行下方两条命令。确认两个哈希值一致后再安装。
3. 双击 `BiliBili-Desktop-Setup-1.4.0-x64.exe` 安装。升级时先退出旧版，确认安装目录和原来一致。

```powershell
Get-FileHash -Algorithm SHA256 .\BiliBili-Desktop-Setup-1.4.0-x64.exe
Get-Content .\BiliBili-Desktop-Setup-1.4.0-x64.exe.sha256
```

<details>
<summary>静默安装与卸载</summary>

安装目录可以自选。卸载命令在安装目录里运行。

```powershell
.\BiliBili-Desktop-Setup-1.4.0-x64.exe /S /D="D:\Apps\BiliBili Desktop" /launch=0
```

```powershell
.\Uninstall.exe /uninstall /S
```

</details>

<details>
<summary>本地编译、测试与实现笔记</summary>

界面使用 Flutter，视频播放由 libmpv 驱动。Windows x64 构建使用 Flutter 3.50.2 和 Visual Studio 2022 的 C++ 桌面生成工具，包含 MSVC、CMake 和 Windows SDK。Flutter 插件需要系统支持符号链接。

```powershell
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build windows --release
powershell -NoProfile -ExecutionPolicy Bypass -File .\installer\build_installer.ps1
```

`flutter test` 运行离线测试。另用 `flutter test test_live/api_test.dart` 检查公开接口。网络测试依赖实时内容和服务端访问限制，不会发送评论或点赞。

- [v1.1 · 消息定位、楼中楼与弹幕字形](docs/v1.1.md)
- [v1.2 · 分 P 链接、时间戳与分段弹幕](docs/v1.2.md)
- [v1.3 · 高刷滚动实测与复现步骤](docs/v1.3.md)
- [v1.4 · 首页、搜索、消息和播放器排版](https://github.com/ZhaoZan010903/BiliBili-Windows/releases/tag/v1.4.0)

弹幕字体 [Noto Sans SC](https://github.com/google/fonts/tree/main/ofl/notosanssc) 随包附带 [SIL Open Font License 1.1](assets/fonts/OFL.txt)。

</details>

<details>
<summary>片尾彩蛋 · 还记得这张封面吗？</summary>

![早期 README 的概念封面，粉蓝色背景里的悬浮播放器和小电视](docs/images/app_showcase.jpg)

[回到 v1.3.0 的项目首页](https://github.com/ZhaoZan010903/BiliBili-Windows/tree/v1.3.0#readme)，那几张弹幕、三连和直播动图都还在。

</details>

---

<p align="center">
  <img src="installer/assets/bili_icon_256.png" width="52" alt="粉色小电视"><br>
  <strong>哔哩哔哩 (゜-゜)つロ 干杯~</strong><br>
  <sub>本项目与哔哩哔哩官方无隶属关系。</sub>
</p>
