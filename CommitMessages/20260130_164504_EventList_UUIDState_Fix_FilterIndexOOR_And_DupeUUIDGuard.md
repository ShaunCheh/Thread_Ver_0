# 20260130_164504_EventList_UUIDState_Fix_FilterIndexOOR_And_DupeUUIDGuard

## 背景

本次记录涵盖两段连续问题：

1. **筛选切换后滑动导致 `index out of range` 崩溃**（根因：交互状态用 `records` 下标作为身份，筛选后 `records` 变短/变空造成“过期索引”）。
2. 在将状态“UUID 化”后，出现 **`Duplicate values for key` 崩溃**（根因：`records` 中出现重复 `Record.uuid`，而 `Dictionary(uniqueKeysWithValues:)` 会直接 `fatal`）。

## 问题 1：筛选切换后立刻滑动崩溃（index out of range）

### 复现操作

- 在 “全部” thread 中，选一个 event 固定在顶部（pinned/anchored）。
- 切换到某个 thread（筛选后可能使 `records` 变为空）。
- 立刻滑动列表区域（触发命中路径），发生崩溃。

### 修改前：关键实现（使用数组下标作为身份）

- `anchoredIndex/pinnedTopIndices/selectedIndices` 等状态长期持有 `Int` 下标。
- `records` 被筛选替换后，下标不再有效，但命中逻辑仍会访问 `records[aIndex]`。

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: checkBlueCircleTap(at:)
// Before: anchoredIndex 为 Int，下标可能在筛选后失效，导致 records[aIndex] 越界
if let aIndex = anchoredIndex, anchoredEdge != .none {
    let record = records[aIndex] // <- 当 records.count == 0 时必崩
    // ...
}
```

### 修改后：根因级修复（状态 UUID 化 + 映射）

核心原则：

- **长期交互状态用稳定 ID：`Record.uuid`**
- **需要数组下标时，临时将 UUID resolve 成当前 `records` 的 index**
- **在 `records didSet` 中重建映射并收敛状态**（筛选后不在新数据集里的记录，自动取消 pinned/selected/anchored）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: records didSet
// After: records 更新后重建 uuid->index 映射，并收敛交互状态，避免 stale index
recordIndexByUUID = ... // uuid -> index
let currentUUIDs = Set(recordIndexByUUID.keys)
selectedRecordUUIDs = selectedRecordUUIDs.intersection(currentUUIDs)
pinnedTopRecordUUIDs = pinnedTopRecordUUIDs.filter { currentUUIDs.contains($0) }
pinnedBottomRecordUUIDs = pinnedBottomRecordUUIDs.filter { currentUUIDs.contains($0) }
anchorStack = anchorStack.filter { currentUUIDs.contains($0.uuid) }
if let a = anchoredRecordUUID, !currentUUIDs.contains(a) {
    anchoredRecordUUID = nil
    anchoredEdge = .none
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: checkBlueCircleTap(at:)
// After: anchored/pinned 改为 UUID resolve，resolve 失败则跳过，不访问 records[过期下标]
if let uuid = anchoredRecordUUID, anchoredEdge != .none, let aIndex = resolveIndex(uuid) {
    let record = records[aIndex]
    // ...
}
```

## 问题 2：UUID 状态化后遇到 Duplicate UUID 崩溃

### 现象

在 `records didSet` 构建映射时出现：

> Thread 1: Fatal error: Duplicate values for key: '<some-uuid>'

### 根因

`Dictionary(uniqueKeysWithValues:)` 要求 key 唯一；当 `records` 数组中出现重复 `Record.uuid` 时会直接 `fatal`。

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: records didSet
// Before: uniqueKeysWithValues 遇到重复 uuid 会直接崩溃
recordIndexByUUID = Dictionary(uniqueKeysWithValues: records.enumerated().map { ($0.element.uuid, $0.offset) })
```

### 修复：允许重复 UUID 不崩溃，并打日志用于定位上游数据问题

- 改为手动构建 `recordIndexByUUID`：保留“第一次出现”的 index。
- 发现重复时，输出 `Debugger.error`：包含重复 UUID 的数量与样例（uuid 前缀、重复出现的索引、time/type/detail 前缀）。

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: records didSet
// After: 手动构建映射，重复 uuid 不 fatal；输出诊断日志（用于进一步定位为何 records 中会出现重复 uuid）
var tmpIndexByUUID: [String: Int] = [:]
var dupIndicesByUUID: [String: [Int]] = [:]
for (i, r) in records.enumerated() {
    if tmpIndexByUUID[r.uuid] == nil {
        tmpIndexByUUID[r.uuid] = i
    } else {
        dupIndicesByUUID[r.uuid, default: [tmpIndexByUUID[r.uuid]!]].append(i)
    }
}
if !dupIndicesByUUID.isEmpty {
    Debugger.error("🧨 duplicateRecordUUID detected | ...")
}
recordIndexByUUID = tmpIndexByUUID
```

## 结果

- **筛选切换导致 records 变空/变短时**：anchored/pinned/selected 不再依赖“过期下标”，不会因滑动触发命中而越界崩溃。
- **records 内存在重复 uuid 时**：不再因建表崩溃，改为输出高信号日志，便于继续追上游数据来源。

