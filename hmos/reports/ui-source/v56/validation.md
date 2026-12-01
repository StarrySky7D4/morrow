# v56 随身听在线歌词

2026-12-02 的 HMOS 调试版为 `0.1.0-hmos-dev.46` / `1000046`。从播放列表打开「搜索歌词」时，搜索弹层预填曲名和歌手。候选行显示歌曲、歌手、专辑、歌词类型和时长，选择一项后将歌词保存到弹层对应的曲目。[Windows 搜索弹层](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/music/lyrics_dialog.dart)

「自动联网补全歌词」默认关闭。开启后，缺少歌词的当前曲目可向 LRCLIB 查询。Rust 曲库根据曲名、歌手和时长匹配，优先采用同步歌词，遇到无法确定的版本时提示手动选择。已有文件歌词或内嵌歌词时沿用现有歌词。手动搜索与自动开关独立，关闭搜索弹层或关闭开关会撤销相应的在途请求。[Windows 匹配流程](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/music/music_controller.dart#L322-L407) · [LRCLIB 接口](https://github.com/tranxuanthang/lrclib/blob/main/ARCHITECTURE.md#api-surface)

## 模拟器验证

| 场景 | 最终包结果 |
| --- | --- |
| TripleFold 自动补全 | 通过系统选择器导入没有内嵌歌词的 243 秒合成静音 WAV。开启自动补全后，设备连接 LRCLIB，Rust 选中同步歌词。全文读回 41 行、1625 字节。 |
| TripleFold 重启恢复 | 结束进程后重新打开。列表直接显示已保存的 LRCLIB 来源，全文摘要与重启前一致。 |
| TripleFold 手动搜索 | 关闭自动补全后打开搜索弹层。曲名与歌手自动填入，截图可见六个候选及其专辑、歌词类型和时长。手动选择纯文本版本后读回 51 行、1184 字节。 |
| Pura X View2 升级 | 安装最终包，系统读回版本 `1000046` 并打开工作台概览。 |

两台设备均为 API26 x86_64 模拟器。ARM64 运行、正式签名、同目录 LRC 自动查找、封面和格式解密仍待验证或实现。

## 构建与回归

- 207 项 Rust 测试通过，默认套件有 20 项忽略。新增用例覆盖自动开关的默认值、持久化和原操作重试。
- 1389 项 ArkTS 和工具回归通过，覆盖 64 个测试文件，202 项输入的摘要在执行前后一致。新增检查覆盖搜索参数和候选选择、旧候选失效、自动匹配后重启、并发读取本地歌词、关闭弹层和关闭自动开关后丢弃迟到的响应。
- 双 ABI API26 调试包 `dev46-final.hap` 为 32,538,755 字节，SHA-256 为 `38DC79981213269D3187D146BF2D5BAAFE97C5DA6F21DB2586055A975AD55188`。x86_64 Rust 静态库 SHA-256 为 `B7AAD17F4D933E52B03E6D105648E6CFD4645FE6B3BCFD301267696C8C132D05`，ARM64 为 `50DD1A2C125C3FA18D331B58B84FDAE5D74E75A6C0DE600709E52D50E7F1C982`。本地记录位于 `hmos/.build/v56-online-lyrics/`。
