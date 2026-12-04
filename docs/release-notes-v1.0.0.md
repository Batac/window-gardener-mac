# 窗口园丁 macOS 版 v1.0.0

一只戴草帽、穿薄荷绿毛衣的小黑猫，住在你窗口的上沿，顺手替你照看一排窗台小花。

这是 [buyicxp/window-gardener](https://github.com/buyicxp/window-gardener)（Windows / C++ / Win32）的 **macOS 原生移植版**：Swift + AppKit 重写，单个 `.app` 约 11 MB，免安装、无第三方依赖、**不申请任何系统权限**（不要辅助功能、不要录屏、不联网）。

![站在窗台](https://raw.githubusercontent.com/Batac/window-gardener-mac/main/docs/shot-ledge.png)

---

## ✨ 这一版能做什么

- **吸附窗口**：贴到任意窗口的顶沿上，窗口拖动、缩放、关闭，猫每帧跟着走
- **窗台花园**：按窗口宽度长一排花，8 种植物 × 3 个阶段，**只有浇过水才往上长**
- **自己当花匠**：判断哪株渴了，走过去浇水 —— 水壶、尾巴卷壶、抬后腿三套动作轮换，带水花；顺手松土
- **完整攀爬链**：摔落 → 落地压扁 → 走回窗边 → 起跳扒住窗角 → 贴着侧壁往上爬 → 扒着窗沿翻上去
- **拎起来会甩**：钟摆物理 + 8 档姿态混合，松手会摔一跤或者被甩飞；鼠标停在它身上会停下让你摸
- **眼神跟着你**：瞳孔实时瞟着鼠标，一个身位内盯得紧，远了慢慢转回去
- **抓蝴蝶**：花开会招来蝴蝶，猫会压低身子盯住、扑、挥爪、跳起来抓
- **自己种花**：右键某朵花换品种（8 种）或拔掉，右键空地再种一朵
- **草地只跟窗口走**：猫被丢到桌面 / Dock 上时，草地留在原窗口不动
- **丢下去也能回来**：掉到屏幕底部 → 走到 Dock 侧面贴着爬上来，偶尔有只蝴蝶把它驮上来

## 📦 下载

按你的芯片选一个：

| 芯片 | 文件 | 大小 |
|---|---|---|
| **通用**（Apple Silicon + Intel 都能跑，拿不准就下这个） | `window-gardener-macos-universal.zip` | 10.5 MB |
| Apple Silicon（M1 / M2 / M3 / M4…） | `window-gardener-macos-arm64.zip` | 10.3 MB |
| Intel（x86_64） | `window-gardener-macos-x86_64.zip` | 10.3 MB |

校验和见 `SHA256SUMS.txt`。要求 **macOS 13 或更新**。

## 🪟 Windows 版（原作者的）

原项目本来就是 Windows 的。为了省得到处找，这里一并提供它最新发布的 Windows 包 —— **原样转载，未做任何修改**：

| 平台 | 文件 | 大小 |
|---|---|---|
| Windows 10 / 11 x64 | `window-gardener-v1.1-win64.exe` | 9.8 MB |

来源：[buyicxp/window-gardener v1.1.0](https://github.com/buyicxp/window-gardener/releases/tag/v1.1.0)（MIT，版权归原作者）。
SHA-256：`074516cf1bc5c3cadfff285537fb9dd11de870e561bb6672491a510797af89e8`（与上游发布页一致）。

## 🚀 安装

1. 解压，把 `窗口园丁.app` 拖进「应用程序」
2. **首次打开会被 Gatekeeper 拦一次**（应用未做代码签名与公证）：右键 → 打开，或者在终端里
   ```bash
   xattr -dr com.apple.quarantine "/Applications/窗口园丁.app"
   ```
3. 双击即用。猫会出现在当前前台窗口的上沿

## 🕹 用法

| 操作 | 效果 |
|---|---|
| 左键按住猫 | 拎起来（会甩），松手掉落或甩飞 |
| 鼠标停在猫身上 | 定住让你摸 |
| 右键小猫 | 设置面板：小猫大小 / 草坪浓密 / 花朵大小 |
| 右键花或空地 | 换品种 / 拔掉 / 再种一朵 |
| 菜单栏图标 | 设置、暂停、重置这排花、回到最近的窗口、放一只蝴蝶、退出 |
| `⌥⌘P` / `⌥⌘Q` | 暂停 / 退出 |

## 🛠 技术说明

- Swift + AppKit + CoreGraphics，约 3500 行，无第三方依赖
- 透明悬浮窗用 `NSWindow` + `CALayer`；窗口枚举用 `CGWindowListCopyWindowInfo`（因此**不需要任何权限**）
- 主循环默认 `NSTimer` 60 Hz（另有 `CVDisplayLink` 对齐 vsync 的实现，`WG_TICK=displaylink` 可切换）
- 素材 26 组动作 114 帧 + 24 张植物 + 4 只蝴蝶，共 10 MB，全部来自上游项目

## ⚠️ 已知限制

- **窗口位置有约一帧的系统级延迟**：`CGWindowList` 本身比窗口服务器晚一帧提交（实测：`setFrame` 后立刻查询拿到的是上一帧位置，50 ms 后完全追上）。再压只能申请辅助功能权限走 AX 通知，会多一个授权弹窗，这一版没做
- **全屏 App / Stage Manager** 只挂了一般性的行为，没有专门处理
- **多显示器** 没有在真实多屏环境验证过
- **没有自动更新**

## 🙏 致谢

玩法、动作设计、美术素材全部来自 [buyicxp/window-gardener](https://github.com/buyicxp/window-gardener)，按 MIT 许可使用。这一版只重写了 macOS 端的实现。

## 许可

MIT。
