# v66 待办跨屏排序

2026-12-02 调试版为 `0.1.0-hmos-dev.56` / `1000056`。已保存卡片的详情与编辑器共用长按拖动预览和 3 vp 插入线。拖入滚动区域边缘时按 Flutter 的 64 vp 边缘区和每 16 毫秒 12 vp 的步长滚动。列表移动后重新定位插入线，松手按当前行边界计算前后位置。[Flutter 待办行](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/versioned_task_panel.dart#L365-L381) · [Flutter 拖动行为](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/hold_reorder.dart#L19-L82)

有效落位按 TaskId 计算完整顺序，沿用原卡片修订和 Rust `task_reorder` 写入。拖动结束、离开列表或视图切换时收起插入线并停止滚动。过期拖动、空白落点和不可见目标无法提交重排。[共享 Rust 任务实现](../../../shared/plugins/workbench/src/tasks_v2.rs)

拖动开始时读取当前输入代次，锁定此时的卡片修订、TaskId 和编辑器身份。设备诊断确认编辑器规则已就绪时，行上次渲染保存的代次仍可能落后。跨屏移动继续使用拖动开始时的代次，界面切换或卡片修订变动会取消原拖动。

## 构建和回归

- 66 个测试文件共 1,420 项通过，追踪到的 185 个输入文件在执行后哈希一致。新增验证覆盖视图、拖动身份、目标可见性，以及固定手指位置随列表滚动而改变落位方向。
- API26 未签名双 ABI 调试包 `dev56-delivery.hap` 为 32,899,871 字节，SHA-256 `84DA904574C794A4136290D3A3A8891479FAD4E85C1DA6E5D564CD61797018FA`。包内 ARM64 与 x86_64 的四个原生共享库与 dev.55 逐字节一致。
- TripleFold 安装同一调试包，读回 `1000056` 并启动工作台。

## Pura X View2 界面验证

用 dev.55 的正常编辑入口创建一张含 16 条待办的测试卡。升级后读回原卡片和全部 TaskId。候选包中编辑器将 T02 拖到原先屏幕外的 T10 之后，截图记录了带任务名称的拖动预览。交付包重启后读取到同一顺序。

交付包在详情页显示高度 9 像素的插入线，将 T03 拖到原先屏幕外的 T02 之后。其余 15 条的身份和相对顺序核对通过。[OpenHarmony 触摸输入工具](https://github.com/openharmony/docs/blob/master/zh-cn/application-dev/dfx/uinput.md)

交付包在编辑器内也显示同样的插入线，将 T04 拖到原先屏幕外的 T02 之后。两次松手均清除插入线。结束进程并重新打开测试卡后，16 条 TaskId 及完整顺序与最后一次保存一致。

验证覆盖 API26 x86_64 窄屏触控。宽屏待办拖动、物理键鼠、ARM64 真机和正式签名仍待验证。测试卡保留供复查，布局、截图和构建日志位于本地目录 `hmos/.build/v66-task-reorder/`。
