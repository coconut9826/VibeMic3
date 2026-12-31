# Vibe Mic 3

用 DJI Mic 3 发射器控制 Mac 上的听写、发送和撤销。蓝牙直连，无需 USB 接收器。菜单栏面板会显示按下的键、单击或双击、对应快捷键和投递结果。

[下载 v0.1.4](https://github.com/coconut9826/VibeMic3/releases/tag/v0.1.4) · [一键编译](#一键编译安装) · [Homebrew](#homebrew) · [反馈问题](https://github.com/coconut9826/VibeMic3/issues)

**适用范围**　Apple Silicon Mac，macOS 14 及以上，单枚 DJI Mic 3 TX。实测环境为 macOS 26.5、Swift 6.3.3。其他系统和固件组合尚未全面验证。

应用仅把按键转换成快捷键。收音由 macOS 管理，语音转文字由 Codex 或其他听写客户端完成。无需安装虚拟音频驱动。

## 安装

以下三种方式任选一种。应用使用临时签名，未经 Apple 公证。若 macOS 拦截下载的应用，请先核对来源，或从源码构建。无需关闭 Gatekeeper。

### 一键编译安装

需要 Xcode 命令行工具。若尚未安装，在终端执行 `xcode-select --install`，等待安装完成。建议使用较新的 Swift 工具链。

[下载主分支源码](https://github.com/coconut9826/VibeMic3/archive/refs/heads/main.zip)，解压后双击 **Install.command**。也可以在终端执行以下命令。

```bash
git clone https://github.com/coconut9826/VibeMic3.git
cd VibeMic3
./Install.command
```

脚本调用本机 Swift 编译器，运行离线测试并安装到 `~/Applications/Vibe Mic 3.app`，无需 sudo。若同名应用已存在，脚本会停止。更新时先退出并移走旧版，再从最新源码重新安装。安装脚本自本次主分支更新起提供，v0.1.4 标签的源码快照不含该脚本。

### Homebrew

本仓库同时是[第三方 tap](https://docs.brew.sh/Taps)。请保留第一行的完整地址。安装前可检查 [Cask 定义](Casks/vibe-mic-3.rb)。

```bash
brew tap coconut9826/vibemic3 https://github.com/coconut9826/VibeMic3.git
brew install --cask coconut9826/vibemic3/vibe-mic-3
```

若 Homebrew 提示需要信任，请确认来源后只信任此 Cask，再重新执行安装命令。

```bash
brew trust --cask coconut9826/vibemic3/vibe-mic-3
```

此方式安装 Release 的预编译包。更新使用 `brew update && brew upgrade --cask coconut9826/vibemic3/vibe-mic-3`。卸载使用 `brew uninstall --cask coconut9826/vibemic3/vibe-mic-3`。

### 手动下载

从 [Releases](https://github.com/coconut9826/VibeMic3/releases/latest) 下载对应的 macOS arm64 ZIP 和 SHA256SUMS。在下载目录执行 `shasum -a 256 -c SHA256SUMS`，确认校验通过后解压并移到「应用程序」。手动安装和源码安装的版本退出后可直接移至废纸篓。

## 第一次使用

1. 在 Mac 蓝牙设置中连接一枚 Mic 3 TX。启动应用，允许蓝牙访问，点击菜单栏麦克风图标。
2. 保持「发送快捷键」关闭，短按设备按键，在反馈区确认手势。点击「录制」自定义快捷键，Esc 取消。也可以从菜单选择预设或禁用。
3. 在「系统设置 → 隐私与安全性 → 辅助功能」中授权 Vibe Mic 3，再开启「发送快捷键」。切到目标窗口后试用。建议先在空白文稿测试，回车可能直接发送消息。

| 操作 | 全新安装默认值 | 识别方式 |
| --- | --- | --- |
| 录制键单击 | 未绑定 | 只响应单击，420 ms 内忽略重复操作 |
| 配对键单击 | ⌃⌥D | 等待 420 ms 确认未双击 |
| 配对键双击 | 未绑定 | 420 ms 内两次独立报告，仅触发双击 |

**请勿长按配对键**，以免进入配对模式。录制键可能同时触发设备内录。软件不能拦截硬件原有功能。

## 诊断与隐私

- 连接正常但没有动作时，检查是否已开启发送、对应手势是否绑定、目标应用快捷键是否一致。重启或改动绑定会关闭发送，升级后可能需要重新授权辅助功能。
- 听写时音频帧可能暂停，按键通道仍会监听。连接超时请退出其他占用蓝牙串口的软件，再点「重连」。
- 「已向系统投递」只表示应用发出了快捷键。前台切换、安全输入、按键冲突或事件过期都可能阻止投递。
- 诊断日志在本机保留最近 300 行，可从面板清空。文件位于 `~/Library/Logs/VibeMic3/diagnostic.log`，包含时间、连接状态、帧数、短包状态和按键处理结果。应用不保存录音、输入文本或窗口标题。提交问题前请脱敏，不要附上完整个人日志。

## 构建与测试

在源码目录运行。构建脚本使用系统工具、Swift 和 /usr/bin/python3，生成本机临时签名的应用。

```bash
./build.sh
"build/Vibe Mic 3.app/Contents/MacOS/VibeMic3" --system-test
"build/Vibe Mic 3.app/Contents/MacOS/VibeMic3" --probe
```

构建包含离线报文回放与手势测试。系统测试使用隐藏窗口和临时偏好，不向其他应用发送按键。实机探针需要先退出正在运行的应用，连接后收集帧数并退出。

## 致谢与许可

本项目独立改编自 [Misakago/dji-vibe-mic](https://github.com/Misakago/dji-vibe-mic/tree/7486d2226c85e3856bf65bdd652065047120dd5e)，与 DJI、Apple 和 OpenAI 无官方隶属关系。快捷键处理、录制组件和图标来自上游。Mic 3 报文解析基于蓝牙实测。保留上游版权声明，按 [MIT 许可证](LICENSE) 开源。
