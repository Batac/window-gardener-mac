# 开发用的小工具

不是程序的一部分，只是调试时用的两个 Swift 小脚本。

## GhostWindow.swift —— 一个固定的"假窗台"

```bash
swiftc -O Tools/GhostWindow.swift -o /tmp/ghost && /tmp/ghost
```

开一个 1000×600 的普通窗口，摆在屏幕中间偏下，方便反复观察猫怎么站窗台、花园怎么长。

## mouse.swift —— 合成鼠标事件

```bash
swiftc -O Tools/mouse.swift -o /tmp/mouse
/tmp/mouse move 800 400
/tmp/mouse down 800 400
/tmp/mouse up 800 400
```

需要终端有「辅助功能」权限；没有权限时事件会被系统丢弃（不报错）。
