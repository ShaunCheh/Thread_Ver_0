20260206_101852

## 现象与目标
现象：缩小进入泳道模式后，你观察到**第一个泳道（lane0）**里看起来把“没有 Thread 的 Event”也混进来了。

目标（方案一）：把“无 Thread（`threadRefs` 为空 / refs 全部失效）”拆成一条**独立泳道**，并按你选择的布局：**无Thread放最左（level=0）**，所有真实 Thread 整体右移（从 level=1 开始）。从几何上彻底避免“无Thread与最活跃Thread同列混排”的视觉问题。

---

## 根因（修改前为什么会混）
`rebuildRecordLevelsCache()` 对 `threadRefs` 为空的 record 直接返回 `level=0`；同时最活跃 Thread 也会被赋予 `level=0`，于是两类事件天然同列出现。

```swift
// Thread_Ver_0/EventMap/EventList.swift
// func rebuildRecordLevelsCache()  (修改前的关键逻辑)
let level: Int = {
    guard let refs = r.threadRefs, !refs.isEmpty else { return 0 } // 无Thread => level=0
    return refs.compactMap { levelByThreadUUID[$0] }.max() ?? 0     // 最活跃Thread也可能是 0
}()
```

并且在泳道绘制里，旧的 `mainThreadUUID(for:)` 对无 refs 返回 nil，使得这些“无Thread卡片”不会挂到任何泳道节点上，但因为它们仍在 `cardLvl=0` 的同一列里，视觉上就像“混到 lane0 里”。

---

## 方案一落地：无Thread独立泳道（放最左）

### 1) 引入无Thread泳道 pseudo UUID/标题（仅绘制用）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 文件级常量：无Thread泳道标识（不会写入数据文件）
fileprivate let eventListUnthreadedLaneUUID: String = "__lane_unthreaded__"
fileprivate let eventListUnthreadedLaneTitle: String = "无Thread"
```

### 2) 真实 Thread level 整体右移（为无Thread预留 level=0）

修改前：thread level = idx（最活跃 thread 为 0）

修改后：thread level = idx + 1（最活跃 thread 为 1）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// func rebuildThreadLevelsCache()
for (idx, t) in sorted.enumerated() {
    // 方案一：为无Thread预留 level=0，真实 Thread 从 level=1 开始
    levelByThreadUUID[t.uuid] = idx + 1
}
```

### 3) record level：noRefs / orphanRefs 统一归入 level=0

修改前：refs 存在但 threads 中找不到时也会落到 0（但语义不清晰）

修改后：显式将 refs 全失效（`knownLevels.isEmpty`）也归入 0（无Thread泳道）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// func rebuildRecordLevelsCache()
let level: Int = {
    guard let refs = r.threadRefs, !refs.isEmpty else { return 0 } // 无Thread => level=0
    let knownLevels = refs.compactMap { levelByThreadUUID[$0] }
    // refs 全部失效（threads 中找不到）：归入“无Thread泳道”（level=0）
    guard !knownLevels.isEmpty else { return 0 }
    return knownLevels.max() ?? 0 // 正常情况下 >= 1
}()
```

### 4) 泳道绘制：lanePairs 前插无Thread；mainThreadUUID 将 noRefs/orphanRefs 映射到无Thread泳道

#### 4.1 lanePairs：把无Thread泳道放最左

```swift
// Thread_Ver_0/EventMap/EventList.swift
// EventListDrawView.draw(_:) lane block
var lanePairs: [(key: String, value: Int)] = [(key: eventListUnthreadedLaneUUID, value: 0)]
lanePairs.append(contentsOf: levelByThreadUUID.sorted { $0.value < $1.value })
```

#### 4.2 mainThreadUUID：无 refs / refs 全失效 -> 无Thread泳道

```swift
// Thread_Ver_0/EventMap/EventList.swift
// EventListDrawView.draw(_:) lane block
func mainThreadUUID(for recordIndex: Int) -> String {
    guard recordIndex >= 0, recordIndex < records.count else { return eventListUnthreadedLaneUUID }
    let refs = records[recordIndex].threadRefs ?? []
    guard !refs.isEmpty else { return eventListUnthreadedLaneUUID }

    let knownRefs = refs.filter { levelByThreadUUID[$0] != nil }
    guard !knownRefs.isEmpty else { return eventListUnthreadedLaneUUID }

    // 已知 Thread：按 lastActivity 选主 thread（保持旧语义）
    // ...
    return bestUUID
}
```

#### 4.3 laneX：支持 pseudo UUID（无Thread强制 lvl=0）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// EventListDrawView.draw(_:) lane block
func laneX(for threadUUID: String) -> CGFloat? {
    let lvl: Int
    if threadUUID == eventListUnthreadedLaneUUID {
        lvl = 0
    } else {
        guard let l = levelByThreadUUID[threadUUID] else { return nil }
        lvl = l
    }
    let raw = drawingBounds.minX + 12 + CGFloat(lvl) * indentPerLevel - gapW - lanePanelShiftW
    return raw
}
```

> 注：macOS 分支做了同样的 lanePairs/mainThreadUUID/laneX 改造，保持 iOS/macOS 行为一致。

---

## 日志验证（修改后的预期）
进入 laneMode 后：
- `LaneDiag` 的第一条泳道（first）应该显示为 `无Thread`（level=0）。
- `LaneMix`（按 cardLvl==0 统计）应该主要体现 `noRefs` / `orphanRefs`，**knownRefs 应为 0**（如果不为 0，说明仍有已知 thread 记录被算到了 lvl0，是异常需要继续查数据/缓存）。

```swift
// Thread_Ver_0/EventMap/EventList.swift
// LaneMix(iOS/macOS) 日志（修改后）
// lvl0KnownRefs > 0 视为异常信号
"🛣️ LaneMix(iOS) | lvl0 total=... noRefs=... orphanRefs=... knownRefs=..."
```

