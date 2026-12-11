# v225 文件变更事务与审计回执

2026-12-11 · `codex/ArkTsUI` · Rust 核心源码

## Windows 复用

- 沿用 Windows test.58 的内容格式、回执格式和存储实现。新建及替换保存经校验的原始字节，并在同一事务追加回执。回执绑定操作 ID、授权主体、请求摘要和内容摘要，可经既有审计流程签名，并在重启、备份副本和固定读点中校验。 [Windows 内容暂存](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/core/src/store/file_content.rs) · [Windows 审计回执](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/core/src/store/file_content_receipt.rs)
- 新建、替换、删除和重命名各用专用接口记下单次执行边界。边界记录先于平台调用，重启后仍处于结果未知的操作只能对账。记录结果时同时核对原始计划、目标身份及对应结果类型。 [Windows 文件变更事务](https://github.com/StarrySky7D4/morrow/blob/fb901c5beeb2024ca0d0773667f943fe42e7c386/core/src/store/file_mutation.rs)
- 鸿蒙 SQLite 从 v21 增加 v22 内容表与 v23 回执表。经校验的 v22 暂存记录按历史导入追加回执。暂存字节计入共享配额，回执追加与迁移失败都由事务回滚。

## Windows 宿主验证

- 当前鸿蒙核心源码的 131 项定向测试通过，1 项进程夹具保持忽略。覆盖旧协议请求被通用入口拒绝、重命名的单次执行边界、回执签名和备份读回，以及暂存字节或回执被移除时的查询拒绝。旧库迁移的扩大回归在收紧通用入口前通过了 312 项。
- 将 Windows 的内容、执行边界和进程中断用例移入独立的同源鸿蒙核心副本。通用入口的 16 项断言匹配鸿蒙既有拒绝错误，保留原用例的授权与持久化断言。51 项通过，6 项进程夹具由父测试按需调用。覆盖暂存及迁移中断后的回滚、配额占用及新建、替换、删除的提交边界。

## 设备范围

本次同步核心源码，应用版本仍为 dev214。先前在两台 API 26 模拟器的系统选择器授权共享 Downloads 目录中，向空缺目标执行 `renameat2(RENAME_NOREPLACE)` 均得到 `EINVAL`。平台执行、应用入口、新 HAP 和 ARM64 设备验证待完成。 [v102 设备记录](../v102/validation.md) · [dev214 构建记录](../v224/validation.md)
