<p align="center">
  <img src="docs/icon.png" width="128" alt="VibeKey 图标">
</p>

<h1 align="center">VibeKey</h1>

<p align="center">
  把无线麦克风上的按钮变成任意快捷键，vibe coding 不用碰键盘。
  <br>
  <a href="README.md">English</a> · <b>中文</b>
</p>

<p align="center">
  <img src="docs/screenshot-dark.png" width="720" alt="VibeKey">
</p>

## 为什么做这个

用语音写代码很爽，但每次开始说话前还得伸手去按键盘。很多无线麦克风接收器（比如大疆 DJI Mic 的接收器）上都有按钮，可 macOS 只把它当成媒体键：音量加、播放暂停。

VibeKey 接管这个按钮，改成发送你真正想要的快捷键：唤起语音输入法、按住说话、提交 prompt，都可以。

## 功能

- **学习任意按钮**：点「Add Button」，按一下设备上的按钮就记住了。
- **任意快捷键**：组合键（`⌃⌥Space`、`⌘↩`……），也可以是单独一个修饰键，比如很多语音输入法用的**右 ⌥** 或 **fn**。
- **手势**：一个按钮绑多个快捷键：*Tap* 单击、*Double* 双击、*Long* 长按（0.5 秒）、*Hold*：按住按钮期间一直按住这个键（按住说话），或 *Toggle*：按一下把键按住，再按一下松开。同一个按钮再添加一次，就能绑另一个手势。
- **小键盘也行**：蓝牙或 USB 的小键盘、翻页器和媒体键按钮一样能用。
- **替换原来的功能**：映射过的按钮不会再调音量。同一设备上没映射的媒体键照常工作。
- **不打扰**：默认不显示菜单栏图标，开机自启，再次打开 App 就会弹出设置窗口。

<p align="center">
  <img src="docs/screenshot-learning.png" width="45%" alt="学习按钮">
  &nbsp;
  <img src="docs/screenshot-light.png" width="45%" alt="浅色模式">
</p>

## 安装

需要 macOS 14 或更新版本。

**直接下载**：到 [Releases](../../releases) 下载 `VibeKey.dmg`，打开后把 VibeKey 拖进「应用程序」。App 使用 Developer ID 签名，并已通过 Apple 公证。

**从源码构建**：

```bash
git clone https://github.com/Outblock/vibekey.git
cd vibekey
./build.sh --install    # 编译、签名、复制到 /Applications 并启动
```

自己打 DMG 包：`./build.sh && scripts/make-dmg.sh`，生成 `dist/VibeKey.dmg`。设置 `NOTARY_KEY`、`NOTARY_KEY_ID`、`NOTARY_ISSUER`（App Store Connect API key）会顺便完成公证。

`build.sh` 优先用钥匙串里的 *Developer ID Application* 证书签名，其次 *Apple Development*，都没有就用 ad-hoc。想指定证书，设置 `SIGN_IDENTITY`。签名固定不变，重新编译后就不用重新授权下面的权限。

## 使用

1. 打开 VibeKey，按提示授予两个权限：
   - **输入监控**（Input Monitoring）：读取设备上的按钮
   - **辅助功能**（Accessibility）：发送快捷键
2. 点 **Add Button**，然后按一下麦克风接收器上的按钮。
3. 点 **Set Shortcut**，按下想要的键（也可以只按一个修饰键，比如右 ⌥）。
4. 选 **Tap**、**Double**、**Long**、**Hold** 或 **Toggle**。想给同一个按钮再绑一个手势，点 **Add Button** 再按一次它。

之后想再打开设置窗口，从 Spotlight 或启动台再次打开 VibeKey 即可。

## 原理

- 用 `IOHIDManager` 监听 Consumer Control（媒体键）、Telephony 和键盘三类 HID 设备。
- 有映射的设备会以 `kIOHIDOptionsTypeSeizeDevice` 独占打开，系统就不会再响应它的按钮；没映射的媒体键会重新转发给系统。macOS 不允许 App 独占键盘，所以小键盘上 VibeKey 只是监听，按键本来的作用照样会传给系统：把小键盘的键设成本身没作用的键。
- 快捷键用 `CGEvent` 合成。单独修饰键以 `flagsChanged` 事件发送，并带上左右区分位，所以应用能分清**右 ⌥** 和左 ⌥。

排查问题的日志：`~/Library/Logs/VibeKey.log`。

## 已测试设备

- 大疆 DJI Mic 接收器（系统里显示为 *Wireless Mic Rx*，按钮上报为 *Volume +*）。按住按钮时不发任何信号，开关机键也不会传给电脑，所以用 *Tap* 或 *Toggle*。
- 翰林阅 Free3 翻页器（USB 下叫 *HanLinYue Free3*，蓝牙下叫 *Free3-P*）。蓝牙下修饰键（⌘ ⌥ ⌃）不管按多久都只发约 60 毫秒的点按，*Hold* 用不了。配合微信输入法语音：在翰林阅 App 里把键设成 **R-Alt**，按一下开始说，按任意键结束。蓝牙下它自称 Apple 键盘，F 键会变成媒体键，也不发 Menu 键。

其他发送媒体键的接收器、翻页笔、耳机理论上也能用。欢迎提 PR 或反馈设备情况。

## 致谢

灵感来自 [VIBE FAST](https://github.com/fantasea-code/vibefast)，一个用 AutoHotkey 实现同样功能的 Windows 工具。

DJI 是其所有者的商标，本项目与大疆无关。

## 许可证

[MIT](LICENSE)
