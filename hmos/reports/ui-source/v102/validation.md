# v102 / dev92 文件变更计划与目录发布验证

2026-12-03 · `0.1.0-hmos-dev.92` · `1000092` · `codex/ArkTsUI`

## Windows 参照与 Rust 复用

- 对照 Windows test.58 提交 `fb901c5beeb2024ca0d0773667f943fe42e7c386` 的 `lib/plugins/mutation_execution_manager.dart`、`plugin_runtime/src/file_target/creation.rs` 和 `core/src/store/file_mutation.rs`。Windows 审阅目标、精确内容和操作身份，落盘后再执行。创建先暂存完整内容，再原子发布且拒绝覆盖同名目标。
- 复用原版的相对路径、变更计划、文件内容和结果编码，沿用创建、替换、删除及重命名的协议编号与摘要。鸿蒙的准备事务同时保留原始计划与后续记录所需容量。取消释放预留容量，原始计划仍供重启后查询。原生执行须先接入经过验证的内容暂存、授权和发布能力。
- 复用的 23 项 Windows 编解码和路径测试、新增的 2 项计划事务测试，以及现有的 21 项 I/O 记录与容量回归全部通过。覆盖计划原样读回、取消、末次授权失败回滚、拒绝通过通用接口进入文件执行状态。

## 设备验证

Pura X View2 与 TripleFold 的 x86_64 API 26 模拟器分别安装隔离探针。两次探针均使用应用内系统文件夹选择器取得共享 Downloads 下自建测试目录的描述符。系统指南说明选择器授权为临时读写。 [华为选择用户文件指南](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/select-user-file/)

| 检查 | 两台模拟器结果 |
| --- | --- |
| 独占新建暂存文件、写入并同步文件 | 成功。重选后重复独占创建得到 `EEXIST` |
| 同名目标 | `renameat2(RENAME_NOREPLACE)` 返回 `EEXIST` |
| 将完整暂存文件发布到空缺目标 | `renameat2(RENAME_NOREPLACE)` 返回 `EINVAL`，从暂存子目录发布结果相同 |
| 匿名暂存 `O_TMPFILE` | 返回 `EOPNOTSUPP` |
| 同目录硬链接和描述符链接 | 相对名称及 `/proc/self/fd` 链接返回 `EPERM`，已打开命名文件的空路径链接返回 `ENOENT` |
| 申请专属暂存子目录 | 请求 `0700`，实得 `0771`，目录属主与应用进程不同 |

两台设备的 `seed.txt` SHA-256 均为 `170ef24376bdd8a8b62befa1a4e085386880423127f8d8353c3a0cedbe0ee271`，与写入前的合成原件一致。空缺目标没有出现。探针保留已写入的合成暂存样本，供后续核对。

公开 `fileIo.moveFile` 的冲突选项以应用沙箱路径为输入。面向共享 URI 的 `FileAccess` 移动接口供系统应用使用。 [华为基础文件接口](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-file-fs/) · [OpenHarmony 文件访问系统接口](https://github.com/openharmony/docs/blob/master/en/application-dev/reference/apis-core-file-kit/js-apis-fileAccess-sys.md)

- 首轮隔离探针 SHA-256 `5b1170b44a8618db67bc0e9b824f608e8eda909ec22613f883e3e903c3698f41`。
- 发布能力补测探针 SHA-256 `3c4e2b7c21a527f167f0bb7789d157c5931fc720df5b09bb3d28c9830674a027`。

## 应用包回归

- 核心插件注册表 2 项通过。Rust 宿主 246 通过、20 忽略。ArkTS 界面与工具 1478 项通过。
- ARM64 和 x86_64 原生库与 API 26 未签名调试 HAP 构建通过。应用包 `dev.morrow.hmos` 为 45,845,990 字节，SHA-256 `ff0ff1d940e8725b58cd9c9c2b251a51d14a9a739aaea94a8bf7fe42d0a09251`。
- 两台模拟器安装应用包并读回 `1000092`。概览、草稿、目录读取和目录变化观察面板均可打开。

鸿蒙创建、替换、删除及重命名执行仍待迁移。上述共享目录的原子发布结果适用于本轮 API 26 模拟器及所选目录。ARM64 真机和正式签名待验证。
