# v79 保留草稿导出

2026-12-02 调试版为 `0.1.0-hmos-dev.69` / `1000069`。在「草稿」列表中选择「导出草稿」，可用系统保存选择器将该版本的原始输入和附件导出为一个 ZIP。Flutter 参考实现按同一草稿版本生成恢复目录，HMOS 将对应内容集中到归档中，保存原生 Protobuf 请求。归档用于只读留存和检查。[Flutter 草稿导出](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/plugins/editor_draft_review_native.dart#L126-L263) · [HarmonyOS 保存文件](https://developer.huawei.com/consumer/en/doc/HarmonyOS-Guides/save-user-file/)

Rust 复用现有草稿读取与附件原件校验，按卡片、草稿、版本、保存操作及请求摘要核对本次导出。导出包含 `request.pb`、`raw-values.json`、各附件原件 `asset-N.bin` 和 `manifest.json`。清单记录归档版本与各文件的长度和 SHA-256。写完附件后再次核对草稿版本，成功完成归档后才提示选择位置。HMOS 写入并读回目标文件，用整包长度和 SHA-256 确认保存结果。

## 模拟器验证

Pura X View2 和 TripleFold 均为 API 26 x86_64 模拟器。升级安装后，两台设备均读回 `1000069`。使用已保存的合成草稿，内含 PNG、WAV 和 MP4 各一份。

| 场景 | 结果 |
| --- | --- |
| Pura X View2 取消保存 | 返回草稿列表。下载目录中找不到该次导出的文件，随后能再次打开选择器 |
| 两台设备实际保存 | 在系统选择器中选 Download，确认保存。应用显示「草稿已导出。」 |
| 独立读回两个 ZIP | 每包 770,697 字节，ZIP 校验通过。清单匹配界面选中的草稿和第 4 版请求，全部条目长度与 SHA-256 一致，三件附件和导入时的原件逐字节一致 |
| 重启并恢复编辑 | 通过原草稿记录打开编辑器，读回合成草稿标题 |

ARM64 真机与正式签名待验证。

## 构建与回归

- 66 个界面与工具测试文件，共 1,446 项通过。回读核对 187 个源文件和测试输入的长度与摘要。新增覆盖短读回、同长度内容损坏以及保存选择器期间的返回操作。
- Rust 主机测试 214 项通过，20 项标记为忽略。新增测试核对原始输入、请求摘要、附件字节、版本冲突、写入失败和只读状态。ARM64 与 x86_64 原生构建均通过。
- 双 ABI 未签名调试包 `dev69-draft-export.hap` 为 33,568,262 字节，SHA-256 `332FE898728D8A2D53AC55BAEDE59A5E1666CEE8422537A2D7FFC8DE3071E953`。本地构建回执、设备记录和归档校验在 `hmos/.build/v79-draft-export/`。
