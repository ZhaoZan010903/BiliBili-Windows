<div align="center">

<img src="docs/images/app_showcase.jpg" alt="BiliBili Desktop Showcase" width="860" />

<br/><br/>

<img src="installer/assets/bili_icon_256.png" alt="BiliBili Desktop Icon" width="68" />

# BiliBili Desktop

用 **Flutter Windows + libmpv** 写的哔哩哔哩原生桌面端 · 干杯 ( ゜- ゜)つロ

<p>
  <a href="https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest">
    <img src="https://img.shields.io/badge/下载安装包-v1.3.0%20Windows%20x64-FF6699?style=for-the-badge&logo=windows11&logoColor=white" alt="Download v1.3.0" />
  </a>
  <a href="https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest">
    <img src="https://img.shields.io/badge/单文件安装器-SHA256-00AEEC?style=for-the-badge" alt="校验安装包" />
  </a>
</p>

<p>
  <img src="https://img.shields.io/badge/Flutter-Windows%20Native-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Player-libmpv%204K%20HDR-FF6699?style=flat-square" alt="libmpv" />
  <img src="https://img.shields.io/badge/Danmaku-Adaptive%20VSync-00AEEC?style=flat-square" alt="Danmaku" />
  <img src="https://img.shields.io/badge/Live-WebSocket-2AC864?style=flat-square" alt="Live WS" />
  <img src="https://img.shields.io/badge/Theme-浅色%20%2F%20深色模式-18191C?style=flat-square" alt="Light / Dark Mode" />
</p>

[下载安装包](https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest) · [播放与弹幕](#播放与弹幕) · [动效与交互](#动效与交互) · [短视频与直播](#短视频直播与评论区) · [浅色与深色](#浅色与深色) · [安装程序](#安装程序) · [快捷键](#快捷键)

</div>

---

## v1.3.0 更新

- **平滑滚动**。推荐、搜索、动态、消息、评论等列表支持连续滚动和即时反向。拖动滚动条或定位评论会接管当前滚动，触控板平移保留系统手感。
- **高刷新率**。在「我的 → 应用设置」查看当前屏幕刷新率，单独开关平滑滚动或减少动态效果。动效跟随 Windows 的刷新节奏，实际流畅度取决于硬件、窗口和负载。视频保持片源帧率。
- **导航与卡片**。侧栏选中背景与指示条一起移动。首屏卡片依次出现，悬停时封面轻抬。快速点击按钮也有按压反馈，快速返回时转场从当前位置收回。
- **播放体验**。进度条和高能曲线直接重绘，弹幕空档暂停逐帧调度。短视频支持反向滚轮打断翻页，方向键切换立即生效。

[动效设置、实测数据与复现步骤](docs/v1.3.md)

## v1.2.0 更新

- **手机分享到电脑**。按 `Ctrl+K` 粘贴视频、番剧或 `b23.tv` 短链接。分享多 P 视频时保留当前分 P，右键「复制空降链接」还会带上当前播放时间。
- **给评论加时间戳**。视频、番剧和短视频的评论框与楼中楼都支持按时钟按钮插入播放位置。只想要时间文本时，可以在播放器右键选择「复制当前时间点」。
- **定时暂停**。在「播放设置」里选择 15、30、60、90 分钟，也可以让视频或番剧播完这一集就停。直播支持倒计时暂停。
- **长视频弹幕**。根据播放进度加载后续弹幕，修复长视频播放到后半段没有新弹幕的问题。普通视频弹幕列表新增定位当前时间和更新当前时段的按钮。
- **弹幕字体**。推荐字体、微软雅黑和黑体均可即时预览，选择会保存在本机。

[手机版 REA 分析与操作说明](docs/v1.2.md)

## v1.1.0 更新

- **从消息回到评论**。在「回复我的」「@ 我的」「收到的赞」中点击「定位评论」，可直接查看目标评论和楼中楼上下文。评论已删除、不可见或网络异常时会提示，可重试或返回列表。
- **复制并打开评论链接**。点击视频评论的时间复制链接。按 `Ctrl+K` 粘贴链接即可直达该评论，也支持视频链接、AV 号和 BV 号。
- **回复和动态互动**。发送后在原楼层显示服务器确认的内容，失败时保留输入。动态和转发可分别打开评论区，还支持点赞、查看大图和复制动态链接。
- **弹幕预览**。在播放器弹幕设置中预览实际字重、大小和描边。修复固定弹幕残影、反向弹幕和滚动越界，并减少搜索及点赞时的重复排序。
- **桌面交互**。首页支持搜索联想和方向键选词，视频卡片右键菜单支持复制链接和稍后再看。二级页补齐拖动、最大化、最小化与关闭操作。
- **升级与卸载**。安装器优先沿用已登记的安装目录。卸载只移除内置清单中的程序文件，保留用户另外放入的文件。

弹幕使用 [Noto Sans SC](https://github.com/google/fonts/tree/main/ofl/notosanssc)，随包附带 [SIL Open Font License 1.1](assets/fonts/OFL.txt)。关于手机版资源观察、桌面端适配和测试范围，见 [v1.1 说明](docs/v1.1.md)。

## 播放与弹幕

<div align="center">
  <img src="docs/images/danmaku_wave.svg" alt="Danmaku and High-Energy Progress Bar" width="860" />
</div>

<br/>

- **高画质原生硬解**：`libmpv` 驱动，支持 4K / HDR / 1080P60 / AV1 / HEVC / 杜比全景声 / Hi-Res 无损，切画质和音轨不重载画面。
- **高能进度条与进阶工具**：PBP 波峰曲线、雪碧图预览、小电视头滑块、双语双轨字幕、A-B 循环、音量均衡、逐帧播放与右键复制空降坐标。
- **Protobuf 弹幕**。后台 Isolate 解码真实权重，支持智能云屏蔽、防碰撞、底栏 18% 防挡硬字幕、悬停冻结点赞屏蔽与右侧弹幕列表空降。

---

## 动效与交互

全站采用**先快后慢**指数减速曲线（`Cubic(0.19, 1, 0.22, 1)`，退场双向翻转）和物理弹簧，动效快起慢落、随时可打断：

<div align="center">
  <img src="docs/images/motion_showcase.svg" alt="Fast-out-slow-in motion, One-Click Triple, and Fluid Springs" width="860" />
</div>

<br/>

- **三图标共振一键三连**：长按点赞或按住 `Q`，点赞、硬币与收藏同步蓄力微震，蓄满触发 3D 硬币翻转与粒子爆裂。
- **流体物理手势**：视频小窗支持拖拽惯性甩手、四角磁吸与边界阻尼；侧栏指示条带弹性拉伸；弹窗、菜单与悬浮 Toast 全部从触发源展开。
- **键盘零延迟**：`Ctrl+K` 搜索面板与播放器快捷键直出不拖动画，减少高频操作迟滞感。

---

## 短视频、直播与评论区

<div align="center">
  <img src="docs/images/shorts_live_showcase.jpg" alt="Short Video and Live Streaming Showcase" width="860" />
</div>

<br/>

<div align="center">
  <img src="docs/images/live_comments_live.svg" alt="Native Live WebSocket and 1:1 Desktop Comments" width="860" />
</div>

<br/>

- **沉浸式竖屏短视频**：滚轮与方向键利落翻页、双击点赞爆裂、长按 2x 倍速，右侧评论抽屉支持鼠标右滑跟手关闭。
- **原生直播间**：纯 Dart WebSocket 实时接收弹幕、礼物、SC 醒目留言与上舰提醒，支持多 CDN 切线与原画切换。
- **1:1 桌面评论区**：完整图片表情包（小黄脸 / tv小电视 / 热词）、`@` 提及联想、配图灯箱、点击时间锚点空降播放与楼中楼弹窗回复。

---

## 浅色与深色

<div align="center">
  <img src="docs/images/light_dark_toggle.svg" alt="Light and Dark Mode Toggle" width="860" />
</div>

<br/>

内置纯净的**浅色（简洁白）**与**深色（深邃夜）**双模式，侧边栏和设置页一键切换，支持全站 `紧凑 / 标准 / 舒适` 等比字号调节；暗色界面全套中性灰调校，长时间看视频、刷评论都护眼。

---

## 轻快原生架构

<div align="center">
  <img src="docs/images/architecture_perf.svg" alt="Native Performance and Memory Architecture" width="860" />
</div>

---

## 安装程序

前往 [**Releases**](https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest) 下载 **`BiliBili-Desktop-Setup-1.3.0-x64.exe`** 双击即可安装，自带图形安装与卸载向导。

<div align="center">
  <img src="docs/images/installer_welcome.png" alt="欢迎安装" width="275" />
  <img src="docs/images/installer_installing.png" alt="安装进度" width="275" />
  <img src="docs/images/installer_complete.png" alt="安装完成" width="275" />
</div>

静默安装 / 卸载参数（可选）：

```powershell
.\BiliBili-Desktop-Setup-1.3.0-x64.exe /S /D="D:\Apps\BiliBili Desktop" /launch=0
.\Uninstall.exe /uninstall /S
```

---

## 快捷键

| 按键 | 作用 | 按键 | 作用 |
| :---: | :--- | :---: | :--- |
| `Space` | 播放 / 暂停 | `Q`（长按） | 一键三连 |
| `←` / `→` | 后退 / 快进 5s | `D` / `C` / `M` | 弹幕 / 字幕 / 静音 |
| 长按 `→` | 临时倍速播放 | `F` / `W` / `T` | 全屏 / 网页全屏 / 宽屏 |
| `↑` / `↓` | 音量调节 | `,` / `.` | 逐帧前后 |
| `[` / `]` | 上一 P / 下一 P | `Ctrl+K` / `?` | 搜索 / 快捷键表 |

---

## 本地编译

使用 Windows 10/11 x64、Flutter 3.50.2 和 Visual Studio 2022 C++ 桌面生成工具（MSVC、CMake、Windows SDK）。安装 Flutter 插件时需要可用的符号链接支持。

```powershell
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build windows --release
powershell -NoProfile -ExecutionPolicy Bypass -File .\installer\build_installer.ps1
```

`flutter test` 运行离线测试。使用 `flutter test test_live/api_test.dart` 单独检查公开网络接口。后者依赖实时内容、网络和服务端访问限制，不会发送评论或点赞。


---

<div align="center">
  <sub>第三方非官方客户端，仅作个人学习与桌面端开发实践，接口直连哔哩哔哩官方服务 · 干杯 ( ゜- ゜)つロ</sub>
</div>
