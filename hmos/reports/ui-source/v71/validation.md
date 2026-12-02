# v71 工作台按最近添加排序

2026-12-02 调试版为 `0.1.0-hmos-dev.61` / `1000061`。Windows 的卡片编号带创建时间，HMOS 的卡片编号使用随机 UUID。工作台的「最近添加」现在按卡片首次保存进入工作台的顺序排列，数据来自 Rust 读快照内的首条卡片事件，已有卡片也适用。收藏优先和标题排序沿用原 Rust 筛选和排序，同一排序键内较新的卡片在前。[Flutter 卡片编号](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/main.dart#L747-L781) · [Flutter 排序选项](https://github.com/StarrySky7D4/morrow/blob/41a18252914195b0456efc8b74809bdb21ae7eea/lib/plugins/workbench_ids.dart#L47-L54)

HMOS 在共享的卡片快照类型上增加首事件查询。读取顺序与成员筛选共用同一个 SQLite 读事务。旧版原生查询入口保留原协议顺序，回收站继续独立展示和恢复卡片。

## 模拟器验证

- Pura X View2 的同一工作台库中，先保存 `HMOS-v70-favorite-restored`，再保存 `HMOS-v70-favorite-quick`。dev.60 的收藏页显示顺序为 restored、quick。升级到 dev.61 后，同样两张卡按 quick、restored 显示，卡片身份一致。
- 强制停止再启动，读回 quick、restored。对较早的 restored 卡片取消收藏并重新收藏，再读回两张卡，顺序仍为 quick、restored。
- TripleFold 安装同一包，进入宽屏收藏页并确认「最近添加」显示。两台模拟器均为 x86_64，ARM64 真机待验。

## 构建与回归

- Rust 主机测试 213 项通过，20 项显式专项保持跳过。新增实际 Store 测试覆盖乱序卡片编号、数据库重开、旧入口顺序、同标题与同收藏状态的排序，以及后续收藏修订。
- 66 个测试文件共 1,428 项通过。执行后核对 186 个实读输入文件的哈希一致。
- 双 ABI 未签名调试包 `dev61-workspace-recent.hap` 为 32,948,758 字节，SHA-256 `1FA94613AB5F72395727EAC593FD7A56BC4667C42BAF0989661F76A4D20BB1B7`。ARM64 与 x86_64 原生库均已重建。构建、回归及模拟器回执在本地 `hmos/.build/v71-workspace-recent/`。
