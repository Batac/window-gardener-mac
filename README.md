# 窗口园丁 · macOS 版（Window Gardener for macOS）

**中文** | [English](README.en.md)

一只戴草帽、穿薄荷绿毛衣的小黑猫，住在一个个窗口的上沿，顺手替你照看一排窗台小花。

macOS 原生实现：Swift + AppKit + CoreGraphics，**单个 .app 约 11 MB，免安装、无第三方依赖、零系统权限**（不申请辅助功能、不申请录屏、不联网）。

![站在窗台](docs/shot-ledge.png)

> 这是 [buyicxp/window-gardener](https://github.com/buyicxp/window-gardener)（Windows / C++ / Win32，MIT）的 macOS 原生移植版。
> 美术素材、动作设计、玩法规格均来自原项目，按原项目 MIT 许可一并使用。

---

## 它会做什么

- **吸附窗口**：贴到任意窗口的顶沿上。窗口拖动、缩放、关闭，猫每帧跟着走
- **窗台花园**：按窗口宽度长一排花，8 种植物 × 3 个阶段（嫩芽 → 半高 → 开花），**只有浇过水才往上长**
- **自己当花匠**：判断哪株渴了，走过去浇水（水壶 / 尾巴卷壶 / 抬后腿三套动作轮换，带水花），顺手松土
- **一整条攀爬链**：摔落 → 落地压扁 → 走回窗边 → 起跳扒住窗角 → 贴着侧壁往上爬 → 扒着窗沿翻上去
- **互动**：鼠标停在猫身上它会停下让你摸（两套反应轮换）；按住能拎起来甩（钟摆物理 + 姿态混合），松手会摔一跤或者被甩飞
- **眼神**：瞳孔一直瞟着鼠标（一个身位内盯得紧，远了慢慢转回去）
- **抓蝴蝶**：花开了会招来蝴蝶，猫会压低身子盯住、扑、挥爪、跳起来抓
- **自己种花**：右键某朵花可换品种（8 种）或拔掉，右键空地能再种一朵
- **草地只跟窗口走**：猫被丢到桌面 / Dock 上时，草地留在原窗口不动
- **丢下去也能回来**：掉到屏幕底部后，会走到 Dock 侧面贴着爬上来；偶尔有蝴蝶把它驮上来

## 系统要求

- macOS 13 或更新（在 macOS 27 / Apple Silicon 上开发与测试）
- 构建需要 Xcode 或 Command Line Tools（`swiftc`）

## 下载

不想自己编译：去 [Releases](https://github.com/Batac/window-gardener-mac/releases) 按芯片下对应那个包（安装/绕过 Gatekeeper 的说明见下）。

| 芯片 | 文件 |
|---|---|
| 通用（Apple Silicon + Intel 都能跑） | `window-gardener-macos-universal.zip` |
| Apple Silicon（M1 / M2 / M3 / M4…） | `window-gardener-macos-arm64.zip` |
| Intel（x86_64） | `window-gardener-macos-x86_64.zip` |

同一个 Release 里还放了**原作者发布的 Windows 版** `window-gardener-v1.1-win64.exe`（原样转载、未修改，版权与许可归 [buyicxp/window-gardener](https://github.com/buyicxp/window-gardener)）。

## 构建与运行

```bash
git clone <this-repo> && cd window-gardener-mac
./build.sh
open "dist/窗口园丁.app"
```

`build.sh` 会分别编译 arm64 和 x86_64，再用 `lipo` 合成通用包，生成图标、做 ad-hoc 签名，产出三个包：

```
dist/arm64/窗口园丁.app           dist/window-gardener-macos-arm64.zip
dist/x86_64/窗口园丁.app          dist/window-gardener-macos-x86_64.zip
dist/universal/窗口园丁.app       dist/window-gardener-macos-universal.zip
dist/SHA256SUMS.txt
```

拷到「应用程序」里即可。

**未做代码签名与公证**，从网络下载后首次打开会被 Gatekeeper 拦一次：右键 → 打开，或

```bash
xattr -dr com.apple.quarantine "/Applications/窗口园丁.app"
```

## 用法

| 操作 | 效果 |
|---|---|
| 双击 | 猫出现在当前前台窗口的上沿 |
| 左键按住猫 | 拎起来（会像钟摆一样甩），松手掉落或甩飞 |
| 鼠标停在猫身上 | 定住让你摸 |
| 右键小猫 | 设置面板：小猫大小 / 草坪浓密 / 花朵大小（实时生效） |
| 右键花 / 空地 | 换品种、拔掉、再种一朵 |
| 菜单栏图标 | 设置、暂停、重置这排花、回到最近的窗口、放一只蝴蝶、退出 |
| `⌥⌘P` / `⌥⌘Q` | 暂停 / 退出 |

配置文件：`~/Library/Application Support/WindowGardener/config.json`（三个滑块 + 每个应用那排花的存档）。

## 和 Windows 版的差异

| 场景 | 处理方式 |
|---|---|
| 窗口贴着菜单栏（macOS 上极常见） | 窗口上方放不下猫，就站在窗口**内部**的顶沿（贴着标题栏），此时不画草地，免得在人家工具栏上横一条草 |
| 窗口下方有余量 | 和 Windows 版一样站到窗口外沿，草地长在窗口上沿，底角按窗口圆角裁掉 |
| 没有窗口可站 | 落到 Dock 上沿；**草地留在原来那个窗口上**，不跟着走 |
| 被丢到 Dock 两侧的桌面底边 | 掉到屏幕最底 → 沿底边走到 Dock 侧面 → 贴着爬上来（约 30% 概率改成蝴蝶驮上来） |
| 红绿灯按钮 | 猫只在左侧 90 px 右边活动，不挡按钮 |
| 窗口被别的窗口盖住 | 猫和草地一起藏起来，重新露出时再出现 |
| 托盘 | macOS 没有系统托盘，用**菜单栏图标** |

## 已知限制

- **窗口位置有一帧左右的延迟**：`CGWindowList` 本身就比窗口服务器晚一帧提交（实测：`setFrame` 后立刻查询拿到的是上一帧位置，50 ms 后完全追上）。想再压只能申请辅助功能权限走 AX 通知，会多一个授权弹窗，暂时没做
- **全屏 App / Stage Manager** 只挂了一般性的 `canJoinAllSpaces` / `fullScreenAuxiliary`，没有做专门处理
- **多显示器**：坐标与边界裁剪按窗口所在屏幕算，但没有在真实多屏环境验证过
- **Dock 的宽度拿不到**：公开 API 只暴露一个铺满全屏的 Dock 窗口，所以掉落判定用屏宽的一定比例估算
- 没有自动更新

## 开发

```
Sources/
  main.swift     入口
  App.swift      菜单栏、设置面板、花选择器、热键、单实例、配置
  Core.swift     屏幕坐标转换、CGWindowList 窗口枚举与选中
  Art.swift      素材加载、缩放、镜像、逐像素命中、眼神绘制
  Render.swift   透明悬浮窗、画布合成、花园绘制
  Ticker.swift   主循环（默认 NSTimer 60 Hz，可切 CVDisplayLink）
  Pet.swift      引擎：状态机、攀爬、拖拽、花园、蝴蝶
Resources/art/   26 组动作 114 帧 + 24 张植物 + 4 只蝴蝶
Tools/           调试用的假窗台窗口、合成鼠标事件
```

### 调试通道

```bash
WG_DEBUG=1 ./dist/窗口园丁.app/Contents/MacOS/WindowGardener
```

- `WG_DEBUG=1`：每秒打一行状态（帧率、帧间隔、猫的位置/状态）
- `WG_SANDBOX=1`：开一个固定的测试窗台，方便离线观察
- `WG_CAT=1.6` / `WG_PLANT=1.4` / `WG_LAWN=0.8`：覆盖存档里的缩放
- `WG_CONFIG=/tmp/x.json`：换配置路径
- `WG_TICK=timer|displaylink`：切换主循环实现

打开 `WG_DEBUG` 后，往 `/tmp/wg_cmd.txt` 写一行指令就能驱动它：

| 指令 | 作用 |
|---|---|
| `pin <应用名>` / `unpin` | 钉住某个窗口（或解除），方便稳定复现 |
| `drop` / `throw` | 丢到桌面 / 甩出去 |
| `below` / `belowride` | 丢到 Dock 外面的桌面底边；后者强制让蝴蝶驮上来 |
| `thirsty` / `water` | 把花浇干 / 立刻去浇水 |
| `bfly` | 放一只蝴蝶 |
| `plantmenu` / `species <0-7>` | 弹出小花选择器 / 直接换品种 |
| `reset` | 重置这排花 |
| `panel` | 开关设置面板 |
| `dragtest` / `swingtest` | 脚本化地拖一下 / 甩着转圈 |
| `nowin` / `nowinend` | 假装桌面上没有任何窗口 / 恢复 |
| `pause` / `quit` | 暂停 / 退出 |

## 许可

MIT，见 [LICENSE](LICENSE)。

- 玩法、动作设计、美术素材：[buyicxp/window-gardener](https://github.com/buyicxp/window-gardener)（MIT）
- macOS 端代码：本项目

与 Apple 无关；「窗口园丁」是对原项目中文名的沿用。
