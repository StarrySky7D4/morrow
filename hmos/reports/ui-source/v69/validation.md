# v69 分类、阶段与实验记录

2026-12-02 调试版为 `0.1.0-hmos-dev.59` / `1000059`。新建小项目时，直接进入项目页创建或在草稿中改选项目都会以「推进中」开始。已有卡片从其他分类移入项目时，以「计划中」开始。恢复已有草稿时读取其原阶段。[Flutter 新建草稿阶段](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/main.dart#L6156-L6163) · [Flutter 已有卡片改分类](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/main.dart#L4962-L5014)

新建编辑器的全宽分类菜单放在正文下方，已选附件随后显示，导入进度仍靠近导入按钮。实验记录的假设和观察使用常驻标签，输入框分别按 2–4 行和 2–5 行伸缩。分类和阶段显示当前界面语言，选项仍按原有标识写入草稿与 Rust 卡片事务。[Flutter 编辑器表单](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/main.dart#L6349-L6430) · [Flutter 工作台阶段标签](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/plugins/workbench_labels.dart)

## 设备验证

- Pura X View2 在英文界面新建 `HMOS-v69-card-classification`，录入实验字段并从系统选择器导入一份 TXT。选为项目后保留草稿，重启打开同一草稿，读回项目分类、原正文、同一附件和实验字段，随后正式保存。
- 保存后的新项目显示 `In progress`。同一张卡改成实验后显示 `To test`，假设、观察及附件均可读回。改回项目显示 `Planned`，再从英文阶段菜单仅修改阶段并确认 `Completed`。验证结束后恢复原界面语言。
- TripleFold 安装同一调试包并打开工作台。设备为 API26 x86_64 模拟器。宽屏的分类编辑流程和 ARM64 真机仍待验。

## 构建与回归

- 66 个测试文件共 1,427 项通过，追踪的 186 个输入文件在执行后哈希一致。对照 Windows 的 ARB 文件核对九种语言的 126 项分类、阶段和表单标签。
- API26 未签名双 ABI 包 `dev59-classification.hap` 为 32,934,651 字节，SHA-256 `258F83CC4082E9A9CCD12B855DF70982F9491E0DC0300196541AD309D0EA4730`。四个原生共享库与 dev.58 逐字节一致。
- 首轮恢复套件仍按旧的内联分类回调提取代码，生成诊断时耗尽本机测试进程内存。改为验证实际分类方法并限制诊断只输出错误信息后，全套复验通过。构建、回归与设备记录保存在本地 `hmos/.build/v69-card-classification/`。
