# v86 随身听音频容器导入

2026-12-02 的调试版为 `0.1.0-hmos-dev.76` / `1000076`。随身听沿用 Windows test.58 的 49 个容器扩展名映射。导入文件或目录时，NCM、QMC、KWM 等容器进入解码路径。曲库使用解码后识别出的音频扩展名和完整字节。同名 LRC 按原容器文件名匹配，并与曲目一起保存。[Flutter 音频格式表](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/music/audio_formats.dart) · [Flutter 导入流程](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/music/music_controller.dart#L64-L94)

Rust 复用同一参照中的 ABI v1 模块。原文件描述符只读，解码器使用有界内存且无宿主导入。解码通过后才登记曲库用的文件长度、SHA-256 和导入请求。普通音频与歌词继续走原文件流接口。需要外部密钥的版本显示明确提示，HMOS 的密钥提供流程仍待对齐。[固定版本的解码模块](../../../rust/vendor/um-decrypt/README.md) · [Wasmi 内存限制](https://docs.rs/wasmi/1.1.0/wasmi/struct.StoreLimitsBuilder.html)

## 模拟器验证

- TripleFold 从系统文件夹选择器导入合成 KWM 和 NCM 样本。分别显示 13 秒和 16 秒，播放时进度前进，两首均可暂停。结束应用进程并重启后，两首曲目的 ID、歌词来源和两行带时间戳的歌词一致。单文件选择缺少密钥的 KGG 时，显示额外密钥提示，播放列表保持原有两首。
- Pura X View2 使用同一文件夹导入两首。KWM 播放到 2.93 秒后暂停，重启后读回同一曲目 ID 及完整歌词。两台模拟器均安装产品调试包并打开概览和草稿列表。导入验证使用独立测试曲库，当前设备为 API 26 x86_64。
- 首次单文件验证时，选择器用 `%20` 编码文件名中的空格，定位脚本未找到目标。后续以同一 NCM 样本的 `MorrowSingleNcm.NCM` 文件名在 TripleFold 单独导入，曲库显示已保存。16 秒曲目播放进度由 663 毫秒前进至 3,122 毫秒，暂停后结束进程并重启，读回同一曲目 ID。真机播放和正式签名仍待验证。补测证据见本地 `hmos/.build/v87-workbench-parity/single-verified.log`。

## 构建与回归

- Windows test.58 随附的 DLL 与解码模块在 KWM、NCM 合成样本上输出同一 WAV。QMC0 和 MFLAC 的 Rust 输出摘要匹配 Windows 参照的完整目标字节。损坏容器、需要外部密钥、文件读取时改变长度及超限检查均通过。
- Rust 主机测试 226 项通过，20 项标记为忽略。71 个界面和工具测试文件共 1,468 项通过，核对实际读取的 195 个输入。ArkTS 测试覆盖同名歌词与解码后文件的导入恢复，以及解码失败后的缓存收尾。
- ARM64 与 x86_64 构建通过，两种架构的原生库均包含固定解码模块。产品包与独立测试包的原生库差异限于 ELF 构建标识。
- API 26 未签名调试包 `dev76-music-containers.hap` 为 37,410,799 字节，SHA-256 `E1271AE79F30ECF56B93FB0D8AEF2EE0DF8F321EE5D742899FF4E7EBEA0791BC`。构建日志、样本和对照结果存于本地 `hmos/.build/v86-music-containers/`。
