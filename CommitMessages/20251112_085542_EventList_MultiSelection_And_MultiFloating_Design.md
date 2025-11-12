## EventList: 多选中与多悬浮设计 / Multi-Selection & Multi-Floating Design

Date: 2025-11-12 08:55:42

### 背景 / Background

当前实现：
1. 单选中（蓝色）+ 单连线（黄色）+ 单悬浮（栈顶行）。
2. 锚定由 `anchorStack`（selected/linking 层）驱动，保证连线结束后选中行继续悬浮。
3. 需求升级：允许“多行选中”（多蓝高亮）。后续可选：允许“多行同时悬浮”（顶/底或多层）。

### 目标 / Goals

- Phase 1：支持多行选中（多蓝高亮），仍保持“单行悬浮”（最后操作的栈顶行）。
- Phase 2（扩展）：支持多行同时悬浮（顶/底双槽位或多层叠栈）。
- 不破坏现有连线（黄）优先级与虚拟化绘制性能。

---

## Phase 1：多选中 + 单悬浮

### 数据结构调整 / Data Structure Changes

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView
// Purpose: Replace single selected index with a set for multi-selection.
private var selectedIndices: Set<Int> = []            // 多行选中集合
// 现有：private var linkingState: LinkingState?       // 保持不变
// 现有 anchorStack: [AnchorLayer]                    // 继续使用栈决定当前悬浮的唯一行
```

### 红圈点击逻辑 / Red Circle Tap Logic

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesBegan(_:with:)
// Purpose: Toggle selection for multiple rows; push/pop stack layers accordingly.
if let redIndex = checkRedCircleTap(at: touchLocation) {
    // 忽略：若连线活动中（保持原策略）
    if let ls = linkingState { /* linking active: ignore */ }
    else {
        if selectedIndices.contains(redIndex) {
            selectedIndices.remove(redIndex)
            popSelected(redIndex)
            Debugger.log("🔴 [多选] 取消选中: #\(redIndex)")
        } else {
            selectedIndices.insert(redIndex)
            pushSelected(redIndex)
            Debugger.log("🔴 [多选] 选中: #\(redIndex)")
        }
    }
}
```

### 悬浮策略 / Floating Strategy

- 悬浮行 = `anchorStack.last?.index`（仅一个）。
- 当新增选中行：pushSelected(index) → 该行成为悬浮候选（若需要悬浮则在滚动到边缘时 pinned）。
- 连线开始：pushLinking(index) → 连线源临时提升优先级。
- 连线结束：popLinking(index)，栈顶回到最近选中行，悬浮保持。

### 绘制逻辑 / Drawing Logic

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_ rect: CGRect)
// Purpose: Paint multiple blue overlays and a single yellow overlay when linking.
// 1) Yellow (linking source) 优先
if let ls = linkingState { paintYellow(for: ls.sourceIndex) }
// 2) Blue (all selected) excluding yellow source if需要避免覆盖
for idx in selectedIndices { if linkingState?.sourceIndex != idx { paintBlue(for: idx) } }
// 3) 悬浮绘制：已在现有 pinned 分支 (anchoredIndex/anchoredEdge) 内处理
```

### 性能注意 / Performance Notes

- 多蓝覆盖：只对可见行调用；虚拟化仍控制主内容绘制数量。
- 复杂度：O(可见选中行)。一般远低于总行数。

### 验证用例 / Validation Cases

1. 选中多行 → 全部显示蓝色高亮。
2. 最后选中的行滚动到边缘 → 悬浮；其他选中行正常随内容滚动。
3. 开始连线（黄）→ 黄覆盖替换栈顶蓝；其他蓝保持。
4. 连线结束 → 黄消失，栈顶蓝恢复悬浮。
5. 取消栈顶选中 → 栈退回上一选中行（若存在）继续悬浮；若栈空则无悬浮。

### 边界与细节 / Edge Cases

- 重复点击同一红圈：集合切换 + 栈 pop/push；日志明确显示状态变化。
- 选中后立即连线同一行：栈拥有 selected + linking 两层（同 index），连线结束后 selected 层仍在。
- 取消选中但仍有连线活动：selectedIndices 移除不影响黄色连线悬浮；连线结束再重新评估。

---

## Phase 2：多行同时悬浮（扩展设计）

### 方案A：双槽位（Top / Bottom）

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Class: EventListDrawView (extension idea)
private var anchoredTop: Int? = nil
private var anchoredBottom: Int? = nil
// 当行越过顶部阈值：若 anchoredTop 为空或相同 → 占用 top
// 当行越过底部阈值：若 anchoredBottom 为空或相同 → 占用 bottom
```

行为：
- 顶部与底部各“悬浮”一条；滚动过程中动态进入/退出槽位。
- 栈顶仍用于决定当两个候选同时出现时优先哪个槽（或依据滚动方向）。

命中检测扩展：
- 红/绿圈命中需增加 pinnedTopRect/pinnedBottomRect 分支。

### 方案B：多层叠栈（高级）

```swift
// Potential future data structure
private var anchoredTopStack: [Int] = []    // 限制最大层数
private var anchoredBottomStack: [Int] = []
```

复杂点：
- 需要压缩内容绘制高度（顶部栈总高度 + 底部栈总高度）。
- 虚拟化逻辑必须重算可见区域。
- 命中检测与绘制层级冲突处理（遮挡、透明度）。

### 冲突策略 / Conflict Strategy

- 同一行同时满足顶部和底部阈值（极端小高度列表）：优先栈顶；或按“第一次进入的槽”锁定。
- 槽位更替：离开阈值 → 槽位释放（可立即尝试填充下一个候选）。

---

## 推荐实施顺序 / Recommended Sequence

1. 实施 Phase 1（低风险）：改 `selectedIndex -> selectedIndices`，红圈逻辑修改，绘制循环蓝覆盖。
2. 验证日志与性能：选中 1/5/20 行情况。
3. 评估是否需要双槽位（方案A）。若是 → 引入 anchoredTop/Bottom。
4. 有强需求再推进多层叠栈（方案B）。

---

## 日志增强建议 / Logging Suggestions

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesBegan(_:with:)
Debugger.log("🧊 [selectedIndices] = \(selectedIndices.sorted()) stackTop=\(anchorStack.last?.index ?? -1)")
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: draw(_ rect: CGRect)
Debugger.log("[Draw] floating=#\(anchoredIndex.map(String.init) ?? "none") linking=#\(linkingState?.sourceIndex ?? -1) selected=\(selectedIndices.sorted())")
```

---

## 风险评估 / Risk Assessment

- Phase 1：仅增加集合与迭代，风险极低。
- Phase 2 方案A：需要改滚动 pin 判定；命中与绘制需多分支，风险中等。
- Phase 2 方案B：需重构虚拟化边界与布局，风险高，建议延后。

---

## 后续可选优化 / Future Enhancements

- 选中高亮层级顺序：最近选中行蓝色加深或描边。
- 悬浮行视觉强化：顶/底悬浮增加阴影或分隔线。
- 取消选中动画：渐退蓝色覆盖。
- 性能采样：统计 selectedIndices.size 与绘制耗时写入 Debugger。

---

## 实施清单 / Implementation Checklist (Phase 1)

1. Add `selectedIndices: Set<Int>`.
2. Replace all `selectedIndex` references.
3. Update red circle tap logic to toggle membership and push/pop stack.
4. Modify draw(_:) to iterate `selectedIndices` for blue overlays (skip linking source).
5. Add logging of selectedIndices + stackTop + anchoredIndex.
6. Test scenarios (single, multiple, with linking, after linking end, after deselect).

---

## 结论 / Conclusion

通过 Phase 1 的最小改动即可获得多行选中（多蓝）与稳定单悬浮；后续若需求升级再引入双槽位或多层叠栈，不会与现行栈结构冲突。建议先落地 Phase 1 并收集使用反馈。
