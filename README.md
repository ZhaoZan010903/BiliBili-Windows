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
    <img src="https://img.shields.io/badge/单文件安装器-34%20MB-00AEEC?style=for-the-badge" alt="34 MB" />
  </a>
</p>

<p>
  <img src="https://img.shields.io/badge/Flutter-Windows%20Native-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Player-libmpv%204K%20HDR-FF6699?style=flat-square" alt="libmpv" />
  <img src="https://img.shields.io/badge/Danmaku-Protobuf%2060fps-00AEEC?style=flat-square" alt="Danmaku" />
  <img src="https://img.shields.io/badge/Live-WebSocket-2AC864?style=flat-square" alt="Live WS" />
  <img src="https://img.shields.io/badge/RAM-~280%20MB-52C41A?style=flat-square" alt="RAM" />
</p>

[下载安装包](https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest) · [动效演示](#动效与交互) · [2233 娘安装器](#安装程序) · [快捷键](#快捷键) · [本地编译](#本地编译)

</div>

---

<div align="center">
  <img src="docs/images/danmaku_wave.svg" alt="60fps Danmaku and High-Energy Progress Bar" width="860" />
</div>

### 主要特点

- **原生播放**：`libmpv` 硬解，支持 4K / HDR / 1080P60 / 杜比 / 无损音轨、高能进度条、雪碧图预览、双语字幕与番剧续播。
- **弹幕与直播**：Protobuf 分段 60fps 弹幕、防碰撞/悬停冻结/防挡字幕、弹幕列表，以及直播间原生 WebSocket 弹幕、礼物与 SC。
- **完整社区**：首页、竖屏短视频、动态、分区、热搜联想、私信与评论区（图片表情 / `@` 提及 / 楼中楼）、扫码/账密登录和 9 套换肤。
- **轻快不卡**：纯原生渲染，告别 Electron 动辄上 G 的内存占用，稳态在 280 MB 左右。

---

## 动效与交互

全站采用**先快后慢**指数减速曲线（`Cubic(0.19, 1, 0.22, 1)`，退场同步翻转）和物理弹簧，弹窗、菜单、侧栏、小窗和抽屉都可以随时打断跟手：

<div align="center">
  <img src="docs/images/motion_showcase.svg" alt="Fast-out-slow-in motion, One-Click Triple, and Fluid Springs" width="860" />
</div>

- 长按点赞或按住 `Q`：三图标同步蓄力震动、硬币 3D 翻转与粒子爆裂。
- 视频小窗：支持拖拽惯性甩手、四角磁吸与边界橡皮筋阻尼；短视频评论抽屉支持右滑跟手关闭。
- 键盘操作（`Ctrl+K`、播放快捷键等）零延迟直出，不拖动画。

---

## 安装程序

前往 [**Releases**](https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest) 下载 `BiliBili-Desktop-Setup-1.0.1-x64.exe` 直接运行，自带 2233 娘图形安装/卸载向导，免装额外运行库：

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

<sub>第三方非官方客户端，仅作个人学习与桌面端开发实践，接口均直连哔哩哔哩官方服务。</sub>
