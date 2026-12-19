# 屏译 1.3 · 音乐制作与刷新优化

[下载 macOS 14+ 通用版 ZIP](https://raw.githubusercontent.com/973388018/PingYi/main/releases/1.3/PingYi-1.3-macOS14-Universal.zip) · [下载 Apple M6 版 ZIP](https://raw.githubusercontent.com/973388018/PingYi/main/releases/1.3/PingYi-1.3-macOS-M6.zip) · [SHA-256](SHA256SUMS) · [安装和使用指南](../../README.md) · [上一版](../1.2/)

- **通用版** 支持 macOS 14 起的 Intel 和 Apple 芯片 Mac。macOS 14 使用本地词库，未匹配的句子保留原文。macOS 15 及以上可调用系统翻译。
- **M6 专用版** 需要 Apple M6 和 macOS 26 及以上版本。

两个包都使用本地临时签名，未经过 Apple 公证。已在 M6 上验证启动及 macOS 15 适用的翻译任务，并检查两个架构的最低系统要求。未在 macOS 14、15 或 Intel 实机上运行。

- 新增 1,198 条音乐制作术语和 126 条 Blender 离线术语，可在主页选择专业词库。
- 内置混音面板可直接试译。支持 CSV、TSV、JSON 导入，JSON 备份和冲突确认。
- 手动刷新与实时翻译共用识别结果，局部改变只重新识别相关区域。按住 **⌥** 点击刷新可完整重识别。
- 通过 20 项单元测试和窗口、选区、全屏及 Blender 5K 集成测试。音乐效果通过内置面板验证，未逐一实测所有第三方应用。

升级前请导出需要保存的对照文本，退出旧版后在原位置替换应用。自定义术语和偏好继续沿用，系统可能要求重新授予屏幕录制权限。
