<div align="center">

<img src="installer/assets/hero_welcome.jpg" alt="BiliBili Windows Desktop — 2233娘与小电视" width="820" style="border-radius: 14px;" />

<br/>

<img src="installer/assets/bili_icon_256.png" alt="BiliBili Desktop Icon" width="76" />

# 哔哩哔哩 Windows 桌面端 · BiliBili Desktop

**你感兴趣的视频都在 B 站 · 干杯 ( ゜- ゜)つロ**

纯原生 **Flutter Windows + libmpv** 打造的 1:1 B 站桌面客户端  
告别 Electron / WebView 内存黑洞，还原 **60fps Protobuf 弹幕、高能进度条、一键三连与实时直播 WebSocket**

<p>
  <a href="https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest">
    <img src="https://img.shields.io/badge/Download-Windows%20安装包%20v1.0.0-FF6699?style=for-the-badge&logo=windows11&logoColor=white" alt="Download Windows Installer" />
  </a>
  <a href="https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest">
    <img src="https://img.shields.io/badge/Size-34%20MB%20单文件安装器-00AEEC?style=for-the-badge" alt="Installer Size" />
  </a>
</p>

<p>
  <img src="https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011%20x64-0078D6?style=flat-square&logo=windows&logoColor=white" alt="Windows x64" />
  <img src="https://img.shields.io/badge/Engine-Flutter%20%2B%20libmpv-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter + libmpv" />
  <img src="https://img.shields.io/badge/Danmaku-Protobuf%20seg.so%20%C2%B7%2060fps-FB7299?style=flat-square" alt="Protobuf Danmaku" />
  <img src="https://img.shields.io/badge/Live-Native%20WebSocket-00AEEC?style=flat-square" alt="Live WebSocket" />
  <img src="https://img.shields.io/badge/Memory-~200%20MB%20稳态-52C41A?style=flat-square" alt="Low Memory" />
</p>

[立即下载 Windows 安装包](https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest) · [核心特性](#-核心特性) · [2233娘安装器预览](#-专属-2233-娘与小电视安装程序) · [快捷键速查](#-播放器快捷键速查) · [本地编译](#-源码构建与打包)

</div>

---

## ✨ 为什么做这个客户端？

市面上的桌面套壳客户端动辄占用 **800 MB ~ 1.5 GB** 内存，滚动掉帧、弹幕卡顿、高分屏发虚。  
**BiliBili Desktop** 完全基于 **Flutter Windows 原生渲染 + libmpv 硬件解码** 构建，从圆润矢量图标、LV6 闪电盾、60fps 防碰撞弹幕，到长按 `Q` 三图标共振一键三连、2233 娘图形安装器，力求把 B 站的灵动与桌面端的轻快合二为一：

- 🪶 **实机稳态内存仅 ~190–205 MB**：64 MiB 图片纹理上限 + 8 MiB L1 / 160 MiB 磁盘 LRU + 6 档分级图床，离屏页面通过 `TickerMode` 彻底冻结动画，短视频切走即时回收 `libmpv` 缓冲。
- 🎨 **纯正 B 站桌面视觉语言**：6px–8px 利落圆角、全套自定义圆润矢量图标（告别 Android Material 既视感）、9 套官方风格皮肤（含浅色/深色/彩色顶栏）、小电视插画空状态与 `LV0–LV6` 闪电盾徽章。
- ⚡ **丝滑克制的微动效**：严格遵循物理缓动曲线与 `reduceMotion` 无障碍规范，单层 `ShaderMask` 骨架屏、零延迟播放点击、卡片 550ms 延时雪碧图悬停预览、全站一键回到顶部。

---

## 🎯 核心特性

### 🎬 1:1 专业视频 · 番剧 · 直播播放器
| 维度 | 功能亮点 |
|---|---|
| **画质与解码** | `libmpv` 硬件加速，支持 **4K / HDR / 1080P60 / AV1 / HEVC / AVC / 杜比全景声 / Hi-Res 无损**；完整解析 `support_formats`（`大会员` / `限免` / `登录` 徽标），无缝切画质与音轨不重载视频、保留暂停态 |
| **高能进度条与章节** | 官方 **高能进度条（PBP 贝塞尔波峰曲线）**、`videoshot` 雪碧图预览（实例级 3 张显存 LRU）、**小电视头进度滑块**、分段章节高亮与底栏当前章节名、控制条隐藏后常驻 **2px 迷你进度条** |
| **沉浸观看模式** | **宽屏模式（`T`）**、**网页全屏（`W`）**、**真全屏（`F`）**、**滚动自动小窗 & 拖拽画中画**、**关灯模式**、**播完 5 秒自动连播倒计时 + 重播 + 推荐视频网格** |
| **进阶与番剧工具** | **双语双轨字幕 + 字幕字号/背景/边距调节**、**音量均衡（`dynaudnorm`）**、**A-B 循环**、**镜像翻转**、**洗脑循环**、**右键「复制空降坐标（`?t=秒数`）」**、剩余时间切换（`-mm:ss`）、真实 `frame-step` 逐帧、快捷键速查表；番剧支持 **续播记忆、追番、跳过片头片尾、单集评论区** |
| **原生直播 WebSocket** | 纯 Dart 实现 B 站 16 字节二进制帧 + 递归 zlib 实时弹幕协议（`broadcastlv`），同步驱动聊天区与 **直播画布弹幕**，支持 **礼物、彩色 SC 醒目留言、上舰、实时在线人数、原画/蓝光/超清切画质、多 CDN 切线与关注主播** |

### 💬 60fps Protobuf 弹幕引擎 & 1:1 桌面端评论区
- **真·智能云屏蔽与交互弹幕**：后台 `Isolate` 纯 Dart 解码官方 Protobuf `dm/web/seg.so` 分段弹幕，拿回真实 `1–10` 级质量权重；支持亚帧插值 60fps 无抖动滚动、真实像素防碰撞、**硬字幕底部 18% 防挡**、正则/游客/发送者屏蔽、合并重复 `×N`、**屏幕弹幕悬停冻结点赞/复制/屏蔽**，以及详情页右侧 **「弹幕列表」面板**（搜索、排序、点击空降）。
- **完整还原桌面端评论区**：发评区左侧固定 `40px` 用户头像、主评 `42px` 头像（支持挂件与认证闪电标）、楼中楼 `24px` 头像；内置 **真实图片表情分类面板**（小黄脸 / tv小电视 / 热词 / 颜文字）、词边界 `@` 提及联想、评论配图灯箱、点击时间锚点空降播放、UP 置顶/热评/6 阶渐变粉丝牌、点赞火花回弹与楼中楼弹窗回复。

### 👍 三图标共振「一键三连」& 全站功能
- **1:1 协同三连演出**：无边框 25px 大图标工具栏，短按 180ms 防误触绝不闪圈，长按点赞（或全屏按住 `Q`）三图标同步绘制 38px 粉色蓄力环并渐强微震，蓄满瞬间触发点赞倾角回弹 + **真`币`字硬币起跳 3D 翻转** + 星标旋转 + 10 射线粉蓝金粒子爆裂 + **「感谢三连！」** 飘字提示（接入原生 `/x/web-interface/archive/like/triple` 原子接口）。
- **全模块覆盖**：首页（推荐/热门/排行榜/番剧影视/直播）、沉浸式竖屏短视频（粉色大拇指连击爆裂 + 滑出评论抽屉）、动态流、16 分区专属矢量标、顶部聚焦搜索下拉（历史记录 + 双栏 `热/新/梗` 徽标热搜榜）、私信与互动消息中心（`Enter` 发送）、个人中心与 UP 主空间、扫码/账密/短信/Cookie 登录与 9 套主题换肤。

---

## 🎀 专属 2233 娘与小电视安装程序

进入 [**GitHub Releases**](https://github.com/ZhaoZan010903/BiliBili-Windows/releases/latest) 下载 **`BiliBili-Desktop-Setup-1.0.0-x64.exe`**（单文件 34 MB，无需任何运行库，支持自定义目录、桌面/开始菜单快捷方式、开机自启，并完整接入 Windows「设置 → 应用」与同款 B 站图形卸载器 `Uninstall.exe`）：

| 欢迎安装（2233 娘主视觉） | 安装进行中（小电视骑行进度条） | 安装完成（干杯庆贺） |
| :---: | :---: | :---: |
| <img src="docs/images/installer_welcome.png" alt="欢迎安装界面" width="260" /> | <img src="docs/images/installer_installing.png" alt="安装进度界面" width="260" /> | <img src="docs/images/installer_complete.png" alt="安装完成界面" width="260" /> |

> 💡 **静默部署命令行参数**（可选）：
> ```powershell
> # 静默安装到指定目录（不自动启动）
> .\BiliBili-Desktop-Setup-1.0.0-x64.exe /S /D="D:\Apps\BiliBili Desktop" /launch=0
>
> # 静默卸载
> .\Uninstall.exe /uninstall /S
> ```

---

## ⌨️ 播放器快捷键速查

| 按键 | 功能 | 按键 | 功能 |
| :---: | :--- | :---: | :--- |
| `Space` / 单击 | 播放 / 暂停 | `Q`（长按） | **一键三连**（支持全屏 HUD） |
| `←` / `→` | 后退 / 快进 5 秒 | `D` | 开启 / 关闭弹幕 |
| 长按 `→` | 临时 2x / 3x 倍速播放 | `C` | 切换 CC / AI 字幕 |
| `↑` / `↓` | 音量 +5% / -5% | `M` | 静音 / 取消静音 |
| `F` / 双击 | 进入 / 退出全屏 | `[` / `]` | 上一 P / 下一 P |
| `W` | 网页全屏 | `,` / `.` | 上一帧 / 下一帧（`frame-step`） |
| `T` | 宽屏模式 | `0` ~ `9` | 跳转至 0% ~ 90% 进度 |
| `S` | 视频截图（保存并复制路径） | `?` | 打开快捷键速查表 |

---

## 🛠️ 源码构建与打包

### 环境要求
- Windows 10 / 11 (x64)
- Flutter SDK（已启用 Windows Desktop，安装 Visual Studio C++ 桌面开发组件）
- Windows 自带 `.NET Framework 4.x`（用于打包单文件 WPF 安装器，无需额外安装 Inno Setup / NSIS）

### 1. 运行静态检查与测试
```powershell
flutter pub get
flutter analyze
flutter test test/ui_overhaul_test.dart
```

### 2. 编译 Windows Release 应用
```powershell
flutter build windows --release
# 产物位置：build\windows\x64\runner\Release\bili_windows.exe
```

### 3. 一键打包 2233 娘单文件 Windows 安装包
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\installer\build_installer.ps1
# 产物位置：dist\BiliBili-Desktop-Setup-1.0.0-x64.exe
```

---

## 📄 免责声明

本项目为个人学习与桌面端工程实践所构建的**第三方非官方** BiliBili Windows 客户端，所有视频、弹幕、直播与账号接口均直连哔哩哔哩官方服务，项目本身不存储、不中转任何用户数据。请尊重版权并遵守社区规范，仅限学习交流使用。

<div align="center">
  <sub>Made with Flutter, libmpv & ❤️ for Bilibili · 干杯 ( ゜- ゜)つロ</sub>
</div>
