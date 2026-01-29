20260129_165806

## 背景 / 现象

用户明确说明：**现有数据的 Thread 都没有 `parentUUID`**，但仍希望不同 thread 之间产生错位缩进（缩放越小缩进越大），并且：

- **Thread 顺序**：最近有更新的靠左（即更小的 level）
- **层级上限**：不显示层级上限（thread 越多可缩进层级越多）

## 修改前（问题根因）

之前缩进 level 的来源是 **`parentUUID` 的树深度**。当数据里全部 thread 都没有 parent 时：

- 每个 thread 的树深度都为 0
- 于是每条 record 计算出来的 `maxLevel` 也为 0
- 造成“缩小后靠左了，但**没有缩进**”

相关诊断日志会表现为：`maxLevel=0`（即使缩放在变化，缩进量也会被 level=0 抵消）。

## 修改后（方案）

将“缩进 level”的定义切换为 **按 thread 最近活动排序的编号**：

- **活动时间**：`max(该 thread 关联的 record.time, thread.createdAt)`
- **排序**：按活动时间降序（最近更新的 thread 排在最左）
- **level 分配**：排序后 `enumerated()` 的 index 作为 level
- **无上限**：不再限制 level 的最大值（此前树深度实现中曾做过安全上限）

这样即使所有 thread 都没有 parent，也能产生稳定且符合“最近更新靠左”的缩进层级。

## 关键实现（代码引用）

### iOS：`EventListDrawView.rebuildThreadLevelsCache()` + `rebuildRecordLevelsCache()`

- **文件**：`Thread_Ver_0/EventMap/EventList.swift`
- **函数**：`EventListDrawView.rebuildThreadLevelsCache()`
- **函数**：`EventListDrawView.rebuildRecordLevelsCache()`

```970:1022:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
    /// 根据“最近更新的 Thread 靠左”计算 level：
    /// - level=0 最靠左（最新活跃）
    /// - 无层级上限：thread 越多越往右（通过画板水平平移查看）
    private func rebuildThreadLevelsCache() {
        lastActivityByThreadUUID.removeAll(keepingCapacity: true)
        levelByThreadUUID.removeAll(keepingCapacity: true)

        // 1) 先用 thread.createdAt 作为兜底活动时间
        for t in threads {
            lastActivityByThreadUUID[t.uuid] = t.createdAt
        }

        // 2) 用 records 的最新 time 覆盖（字典序可比较新旧）
        for r in records {
            guard let refs = r.threadRefs, !refs.isEmpty else { continue }
            for uuid in refs {
                let current = lastActivityByThreadUUID[uuid]
                if current == nil || r.time > (current ?? "") {
                    lastActivityByThreadUUID[uuid] = r.time
                }
            }
        }

        // 3) 排序：最近更新靠左（desc）
        let sorted = threads.sorted { a, b in
            let ta = lastActivityByThreadUUID[a.uuid] ?? a.createdAt
            let tb = lastActivityByThreadUUID[b.uuid] ?? b.createdAt
            if ta != tb { return ta > tb }
            if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
            return a.title < b.title
        }

        for (idx, t) in sorted.enumerated() {
            levelByThreadUUID[t.uuid] = idx
        }
    }

    private func rebuildRecordLevelsCache() {
        // level 依赖 records（最近活动排序），这里兜底确保最新
        rebuildThreadLevelsCache()

        levelByRecordIndex.removeAll(keepingCapacity: true)
        guard !records.isEmpty else { return }

        var recordsWithRefs = 0
        for (i, r) in records.enumerated() {
            let level: Int = {
                guard let refs = r.threadRefs, !refs.isEmpty else { return 0 }
                recordsWithRefs += 1
                return refs.compactMap { levelByThreadUUID[$0] }.max() ?? 0
            }()
            levelByRecordIndex[i] = level
        }
```

### macOS：`EventListDrawViewMac.rebuildThreadLevelsCache()` + `rebuildRecordLevelsCache()`

- **文件**：`Thread_Ver_0/EventMap/EventList.swift`
- **函数**：`EventListDrawViewMac.rebuildThreadLevelsCache()`
- **函数**：`EventListDrawViewMac.rebuildRecordLevelsCache()`

```3148:3190:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
    private func rebuildThreadLevelsCache() {
        lastActivityByThreadUUID.removeAll(keepingCapacity: true)
        levelByThreadUUID.removeAll(keepingCapacity: true)

        for t in threads {
            lastActivityByThreadUUID[t.uuid] = t.createdAt
        }
        for r in records {
            guard let refs = r.threadRefs, !refs.isEmpty else { continue }
            for uuid in refs {
                let current = lastActivityByThreadUUID[uuid]
                if current == nil || r.time > (current ?? "") {
                    lastActivityByThreadUUID[uuid] = r.time
                }
            }
        }
        let sorted = threads.sorted { a, b in
            let ta = lastActivityByThreadUUID[a.uuid] ?? a.createdAt
            let tb = lastActivityByThreadUUID[b.uuid] ?? b.createdAt
            if ta != tb { return ta > tb }
            if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
            return a.title < b.title
        }
        for (idx, t) in sorted.enumerated() {
            levelByThreadUUID[t.uuid] = idx
        }
    }

    private func rebuildRecordLevelsCache() {
        rebuildThreadLevelsCache()

        levelByRecordIndex.removeAll(keepingCapacity: true)
        guard !records.isEmpty else { return }
        var recordsWithRefs = 0
        for (i, r) in records.enumerated() {
            let level: Int = {
                guard let refs = r.threadRefs, !refs.isEmpty else { return 0 }
                recordsWithRefs += 1
                return refs.compactMap { levelByThreadUUID[$0] }.max() ?? 0
            }()
            levelByRecordIndex[i] = level
        }
```

## 行为变化总结（Before -> After）

- **level 来源**：
  - Before：`parentUUID` 树深度（无 parent 时全部为 0）
  - After：thread 最近活动排序的 index（无 parent 也能错位）

- **“最近更新靠左”**：
  - Before：不支持（只看 parent 深度）
  - After：支持（按 `record.time`/`thread.createdAt` 排序）

- **层级上限**：
  - Before：树深度实现里存在安全上限（防异常过深）
  - After：不设上限（thread 越多层级越多）

