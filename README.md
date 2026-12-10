<div align="center">

<img src="docs/images/app_showcase.jpg" alt="BiliBili Desktop Showcase" width="860" />

<br/><br/>

<img src="installer/assets/bili_icon_256.png" alt="BiliBili Desktop Icon" width="68" />

# BiliBili Desktop

用 **Flutter Windows + libmpv** 写的哔哩哔哩原生桌面端 · 干杯 ( ゜- ゜)つロ

<p>
  <a href="https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest">
    <img src="https://img.shields.io/badge/下载安装包-v1.0.1%20Windows%20x64-FF6699?style=for-the-badge&logo=windows11&logoColor=white" alt="Download v1.0.1" />
  </a>
  <a href="https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest">
    <img src="https://img.shields.io/badge/单文件安装器-34.2%20MB-00AEEC?style=for-the-badge" alt="34.2 MB" />
  </a>
</p>

<p>
  <img src="https://img.shields.io/badge/Flutter-Windows%20Native-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Player-libmpv%204K%20HDR-FF6699?style=flat-square" alt="libmpv" />
  <img src="https://img.shields.io/badge/Danmaku-Protobuf%2060fps-00AEEC?style=flat-square" alt="Danmaku" />
  <img src="https://img.shields.io/badge/Live-WebSocket-2AC864?style=flat-square" alt="Live WS" />
  <img src="https://img.shields.io/badge/Theme-浅色%20%2F%20深色模式-18191C?style=flat-square" alt="Light / Dark Mode" />
  <img src="https://img.shields.io/badge/RAM-~280%20MB-52C41A?style=flat-square" alt="RAM" />
</p>

[下载安装包](https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest) · [播放与弹幕](#播放与弹幕) · [动效与交互](#动效与交互) · [短视频与直播](#短视频直播与评论区) · [浅色与深色](#浅色与深色) · [安装程序](#安装程序) · [快捷键](#快捷键)

</div>

---

## 播放与弹幕

<div align="center">
  <img src="docs/images/danmaku_wave.svg" alt="60fps Danmaku and High-Energy Progress Bar" width="860" />
</div>

<br/>

- **高画质原生硬解**：`libmpv` 驱动，支持 4K / HDR / 1080P60 / AV1 / HEVC / 杜比全景声 / Hi-Res 无损，切画质和音轨不重载画面。
- **高能进度条与进阶工具**：PBP 波峰曲线、雪碧图预览、小电视头滑块、双语双轨字幕、A-B 循环、音量均衡、逐帧播放与右键复制空降坐标。
- **60fps Protobuf 弹幕**：后台 Isolate 解码真实权重，支持智能云屏蔽、防碰撞、底栏 18% 防挡硬字幕、悬停冻结点赞屏蔽与右侧弹幕列表空降。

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

前往 [**Releases**](https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest) 下载 **`BiliBili-Desktop-Setup-1.0.1-x64.exe`** 双击即可安装，自带 2233 娘图形安装/卸载向导，免装任何额外运行库：

<div align="center">
  <img src="docs/images/installer_welcome.png" alt="欢迎安装" width="275" />
  <img src="docs/images/installer_installing.png" alt="安装进度" width="275" />
  <img src="docs/images/installer_complete.png" alt="安装完成" width="275" />
</div>

静默安装 / 卸载参数（可选）：

```powershell
.\BiliBili-Desktop-Setup-1.0.1-x64.exe /S /D="D:\Apps\BiliBili Desktop" /launch=0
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

需要 Windows 10/11 (x64) 与 Flutter Windows Desktop 环境：

```powershell
flutter pub get
flutter build windows --release
powershell -NoProfile -ExecutionPolicy Bypass -File .\installer\build_installer.ps1
```

---

<div align="center">
  <sub>第三方非官方客户端，仅作个人学习与桌面端开发实践，接口直连哔哩哔哩官方服务 · 干杯 ( ゜- ゜)つロ</sub>
</div>
