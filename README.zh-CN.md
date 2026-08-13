<p align="center">
  <a href="README.md">English</a> | <strong>简体中文</strong>
</p>

<p align="center">
  <img src="Resources/AppIcon.png" width="112" alt="TrainBar app icon">
</p>

<h1 align="center">TrainBar</h1>

<p align="center">
  <strong>点一下菜单栏，就知道训练跑到哪里了。</strong><br>
  一个轻量、隐私优先的 macOS 菜单栏工具，用于监控 Python、深度学习和强化学习任务。
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-111827">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple%20Silicon-supported-4CC9F0">
  <img alt="Release v0.1.0" src="https://img.shields.io/badge/release-v0.1.0-2DD4BF">
  <img alt="MIT license" src="https://img.shields.io/badge/license-MIT-FBBF24">
</p>

![TrainBar 匿名示例任务界面](docs/images/trainbar-overview.png)

TrainBar 解决一个很实际的问题：启动实验后，**它还在运行吗？已经跑到哪里了？**

它可以自动发现本机 Python 训练进程；如果加入极简的可选 SDK，还可以精确展示进度、ETA、指标、资源占用和历史记录。数据只在本机处理，不需要账号或云服务。

## 为什么使用 TrainBar？

- **零代码发现：** 无需修改脚本，即可发现 Python、`torchrun`、`accelerate` 和 `deepspeed` 任务。
- **两行代码精确监控：** 可选的零依赖 Python SDK 能提供准确 step、total、速度、ETA 和指标。
- **完全本地：** 没有账号、云服务、浏览器页面、遥测或网络上传。
- **不干扰训练：** 监控是单向且尽力而为的；退出 TrainBar 不会停止训练。
- **开销极低：** `update()` 只更新内存快照，默认最多每秒发送一个本地 datagram。
- **一眼看懂：** Pin 重要任务、拖动排序、归档已完成任务，并查看 CPU、GPU、内存和温度。

## 三种监控精度

| 数据来源 | 是否修改训练代码 | 可以显示的内容 | 标记 |
|---|---:|---|---|
| 进程自动发现 | 不需要 | PID、脚本、运行时间、进程 CPU/内存，以及命令行中可识别的总步数 | `DISCOVERED` |
| TensorBoard | 不需要 | Scalar 指标、最新 step、速度和历史；若命令中包含 total，也会显示总进度 | `TENSORBOARD` |
| Python SDK | 通常 2 行 | 精确 current/total、ETA、指标、完成、失败和中断状态 | `SDK` |

无法确定的数据会明确显示为未知，TrainBar 不会编造进度或 ETA。

## 安装

### 下载 DMG（推荐）

从 [GitHub Releases](https://github.com/Zr93/trainbar/releases/latest) 下载 Apple Silicon DMG，打开后将 **TrainBar** 拖入 **Applications（应用程序）**。

> 当前 v0.1.0 使用 ad-hoc 签名，尚未经过 Apple notarization。首次打开时 macOS 可能提示无法验证开发者，请按下一节操作。

### macOS 提示“TrainBar 未打开”怎么办？

如果看到 **Apple could not verify “TrainBar” is free of malware**，这表示当前安装包尚未经过 Apple Developer ID 公证，并不表示系统检测到了恶意软件。

推荐的打开方法：

1. 在警告窗口点击 **完成（Done）**。
2. 打开 **系统设置 → 隐私与安全性**。
3. 向下找到“已阻止使用 TrainBar”的提示。
4. 点击 **仍要打开（Open Anyway）**。
5. 输入密码或使用 Touch ID，再点击一次 **打开**。

也可以在 Finder 的“应用程序”文件夹中，按住 `Control` 点击 **TrainBar**，选择 **打开**，然后再次确认。

如果上述入口没有出现，技术用户可以只移除 TrainBar 自身的 quarantine 标记：

```bash
xattr -dr com.apple.quarantine /Applications/TrainBar.app
open /Applications/TrainBar.app
```

请只对你从本仓库下载并确认来源的 TrainBar 使用该命令，**不要全局关闭 Gatekeeper**。未来版本计划使用 Developer ID 签名和 Apple notarization，消除这一额外步骤。

### 从源码构建

需要：

- Apple Silicon Mac
- macOS 14 或更高版本
- 带 Swift 6 和 macOS SDK 的 Xcode Command Line Tools

克隆仓库后运行：

```bash
cd TrainBar
./scripts/build_app.sh
open dist/TrainBar.app
```

项目没有第三方 Swift package，也不依赖 Homebrew。完整依赖见 [DEPENDENCIES.md](docs/DEPENDENCIES.md)。

## 快速开始

### 1. 不修改训练代码

打开 TrainBar，然后正常启动训练：

```bash
python train_network.py --epochs 40 --log-dir runs/network
```

TrainBar 会将匹配到的进程放在 **已观测任务（Observed runs）** 中。确认它是训练任务后，可以 Pin 到一级任务列表。

### 2. 使用 Python SDK 获取精确进度

从仓库安装本地 SDK：

```bash
python3 -m pip install ./sdk/python
```

只需增加一个 monitor 和一次 update：

```python
from trainbar import monitor

with monitor(total=10_000, name="LLM Training 1", unit="step") as run:
    for step in range(10_000):
        loss = train_one_step()
        run.update(step + 1, loss=loss)
```

即使 TrainBar 没有启动或被关闭，SDK 也只会静默丢弃本地事件，训练循环仍会正常继续。更多示例见 [examples/README.md](examples/README.md)。

## 菜单栏显示示例

在 **设置 → 外观 → 菜单栏** 中选择显示方式：

![TrainBar menu bar label examples](docs/images/menu-bar-modes.svg)

- **仅图标（Icon only）：** 占用空间最小。
- **运行数量（Active count）：** 例如 `Train 3`。
- **数量和进度（Count + progress）：** 例如 `Train 3 · 68%`；进度为所有已知 total 任务的平均值。

设置采用草稿预览，只有点击 **Apply（应用）** 后才会真正生效。

## 主要功能

- 可拖动调整高度、带最大高度和正常滚动的玻璃面板。
- 带序号、可拖动排序的一级训练任务卡片。
- 可定制任务卡模块：进度/ETA、时间、来源、CPU、GPU、内存、速度和指定指标。
- 固定系统资源栏：整机 CPU、GPU、内存和可读取的最高芯片温度（°C）。
- 单任务 CPU 用逻辑核心数显示，例如 `2.9 cores`，避免将 macOS 多核 CPU 百分比误解为 0–100%。
- 详情页展示完整命令、指标曲线、开始时间、持续时间和脚本位置。
- 完成任务自动归档，可逐条删除或确认后全部清除。
- 支持简体中文和英文界面。

在不支持的硬件或 macOS 版本上，GPU 或温度会显示为 `—`。温度取 Apple Silicon CPU/GPU/SoC 中可用的最高有效传感器值，不会估算或伪造。

## 兼容性

SDK 不绑定训练框架，可用于任何 Python loop。目前已明确测试：

- PyTorch and `torch.utils.tensorboard.SummaryWriter`
- Hugging Face `transformers.Trainer`
- PyTorch Lightning `Trainer` + `TensorBoardLogger`
- Stable-Baselines3 PPO
- Python processes launched through `torchrun`, `accelerate launch`, and `deepspeed`

Python SDK 只需要 Python 3.9+ 和标准库；上述训练框架并不是 TrainBar 的运行依赖。具体测试矩阵和已知限制见 [COMPATIBILITY.md](docs/COMPATIBILITY.md)。

## 隐私与安全

- 指标只通过本机 Unix datagram `~/Library/Application Support/TrainBar/trainbar.sock` 传递。
- 没有遥测、分析、账号系统、自动更新器或对外网络客户端。
- 进程发现只读取本机进程列表和工作目录，用于本地展示。
- 不注入 Python，不读取模型权重或数据集。
- 中断训练使用明确的红色按钮并二次确认；退出 TrainBar 本身不会向训练进程发送信号。

完整说明见 [PRIVACY.md](docs/PRIVACY.md)，安全问题请通过 [SECURITY.md](SECURITY.md) 报告。

## 构建与验证

```bash
./scripts/check.sh
./scripts/package_dmg.sh
```

`check.sh` 会构建并签名 app、运行 Swift probes、测试零依赖 Python SDK、验证本地事件传输、进程分组、系统资源采样和归档行为。

DMG 脚本只使用 macOS 自带工具，会检查挂载内容、代码签名并输出 SHA-256。

## TODO

- [ ] 支持监控远程服务器训练。
- [ ] 支持经过完整测试的 Windows 版本。
- [ ] 如果有足够需求，探索手机端 companion app。

欢迎提出功能要求、问题和想法。如果真的有人使用 TrainBar，项目会快速迭代。

## 参与贡献

欢迎提交 Issue 和范围明确的 Pull Request，请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。仓库还包含一个极简的 [`connect-trainbar` skill](skills/connect-trainbar/SKILL.md)，可以帮助 AI coding agent 以最小改动将 SDK 接入现有训练循环。

## License

MIT，见 [LICENSE](LICENSE)。
