---
name: EventList_UUID状态化_修复筛选越界
overview: 将 EventList 交互状态从 records 下标(Int)迁移为 Record.uuid(String)，在 records 更新/筛选切换时做状态收敛与映射，根治 anchored/pinned/selected 在筛选后越界崩溃。
todos:
  - id: uuid-state-types
    content: 在 iOS/macOS draw view 中引入 UUID 状态字段与 uuid->index 映射
    status: pending
  - id: reconcile-on-records-update
    content: 在 records didSet 重建映射并收敛 selected/pinned/anchored 状态
    status: pending
  - id: migrate-pinning
    content: 将 pinned 计算与存储从 index 改为 UUID（计算时 resolve index）
    status: pending
  - id: migrate-hit-and-draw
    content: 将 anchored/pinned 的绘制与蓝圈命中等路径改为 UUID resolve 后访问 records
    status: pending
  - id: migrate-touch-writes
    content: 将红圈/绿圈/其他交互写入点改为写 UUID 状态
    status: completed
  - id: cleanup-assertions-and-logs
    content: 移除临时 assertionFailure，保留关键诊断日志并完成手工验证
    status: pending
---

## 目标

- 根治 `Fatal error: index out of range`：筛选切换导致 `records` 变短/变空时，`anchoredIndex/pinnedTopIndices/selectedIndices` 等不再引用过期数组下标。
- 你已确认语义：筛选后若 record 不在新数据集中，则自动取消该 record 的 pinned/selected/anchored。

## 关键改动点（核心设计）

- **长期状态改用稳定 ID**：用 `Record.uuid` 代表行身份。
- **临时计算才用 index**：新增 `recordIndexByUUID: [String: Int]`，在绘制/命中/几何计算前将 UUID resolve 成当前 `records` 的 index；resolve 失败则跳过并在必要时清理状态。

## 需要修改的文件

- [`Thread_Ver_0/EventMap/EventList.swift`](Thread_Ver_0/EventMap/EventList.swift)
- iOS：`EventListDrawView`
- macOS：`EventListDrawViewMac`

## 具体实施步骤

- **1) 引入 UUID→index 映射与状态收敛**
- 在 iOS/macOS 两个 draw view 的 `records didSet` 中：
  - 重建 `recordIndexByUUID`
  - 生成 `currentUUIDSet`
  - 收敛：
  - `selectedRecordUUIDs = selectedRecordUUIDs ∩ currentUUIDSet`
  - `pinnedTopRecordUUIDs/pinnedBottomRecordUUIDs` filter
  - `anchoredRecordUUID` 不存在则清空并 `anchoredEdge = .none`
- **2) 迁移状态字段（index → uuid）**
- iOS：
  - `anchoredIndex: Int?` → `anchoredRecordUUID: String?`
  - `pinnedTopIndices/pinnedBottomIndices: [Int]` → `pinnedTopRecordUUIDs/pinnedBottomRecordUUIDs: [String]`
  - `selectedIndices: Set<Int>` → `selectedRecordUUIDs: Set<String>`
- macOS：同步同名语义字段（目前代码中对应状态若仍用 index，同步改造）。
- **3) 为现有算法提供 resolve helper（UUID→index）**
- 新增 helper：
  - `func resolveIndex(_ uuid: String) -> Int?`
  - `func uuidForIndex(_ idx: Int) -> String?`（触摸命中产生 index 时用）
- **4) 修改 pinned 计算逻辑以兼容 UUID 状态**
- `computePinnedTopCandidates()` / `computePinnedBottomCandidates()`：
  - 遍历 `selectedRecordUUIDs` → resolve 为 index 列表 → 用既有 `contentRectForRecordIndex` 逻辑计算候选
  - 结果从 index 转回 UUID 存入 `pinnedTopRecordUUIDs/pinnedBottomRecordUUIDs`
- **5) 修改 anchored 判定/绘制/命中路径**
- `updateAnchorPinning(oldOffset:newOffset:)`：
  - `guard let uuid = anchoredRecordUUID, let aIndex = resolveIndex(uuid)`，否则 `anchoredEdge = .none` 返回
- `anchoredPinnedRect(...)` / `anchoredPinnedRectBottom(...)`：
  - 仍接收 `recordIndex`，但所有调用点改为先 resolve UUID 得到 index
- `checkBlueCircleTap(at:)`：
  - pinnedTop/pinnedBottom/anchored 分支改为：遍历 UUID → resolve index → 才访问 `records[index]`
  - 不再允许任何路径直接用过期 index 访问 `records[...]`
- **6) 修改红圈/绿圈/橙圈等点击逻辑的写入点**
- 触摸命中得到 `recordIndex` 后，统一先取 `uuid = records[recordIndex].uuid`，再对 `selectedRecordUUIDs/anchoredRecordUUID/...` 做增删与 push/pop。
- **7) 清理临时“止血型 assertionFailure”与补充证明日志**
- 当前为定位原因加了 `assertionFailure("Index out of range...")`；UUID 迁移完成后：
  - 移除这些会导致 Debug 崩溃的 assertion（保留 `Debugger.error` 打印即可）
  - 保留 `recordsDidSet` 的“状态收敛前后摘要日志”，用于后续验证不会再出现 stale index。
- **8) 验证用例（手工）**
- 复现路径：在“全部”固定一条到顶部 → 切换到某个 thread（可能导致 filteredRecords 为空）→ 立刻滑动。
- 预期：不崩溃；若目标 record 不在新筛选结果中，anchored/pinned/selected 自动清理；控制台出现“状态收敛”日志。

## 风险与边界

- 该改造会触及 `EventList.swift` 中多处依赖 `Int index` 的逻辑（绘制、命中、堆叠、锚定、连线状态）。为避免行为回归，将保持几何/滚动算法不变，仅替换“身份存储方式”。