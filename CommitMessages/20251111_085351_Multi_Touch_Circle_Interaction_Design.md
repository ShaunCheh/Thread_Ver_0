# 多点触摸圆圈交互设计方案

**时间**: 2025-11-11 08:53:51  
**类型**: 设计文档  
**平台**: iOS  
**功能**: EventList 多点触摸协调

---

## 📋 需求描述

### 当前实现（单点触摸）

```
触摸开始 → 检测是否在圆圈上
  ├─ 是 → isCircleTouching = true → 阻止所有滚动
  └─ 否 → isCircleTouching = false → 允许滚动
```

**问题**：用一个布尔值控制整个视图，无法区分多个触摸点。

---

### 新需求（多点触摸场景）

**场景描述**：

1. **touchA**：点击在绿色圆圈内
   - 优先由绿色圆圈响应
   - 在控制台输出哪个圆圈被点击
   - 手指不离开屏幕

2. **touchB**：点击在非圆圈区域
   - 上下移动触发列表滚动
   - 列表滚动导致圆圈位置变化

3. **关键要求**：
   - touchA 锁定的圆圈会随列表移动
   - 但由于 touchA 未结束，仍由当时被点击的圆圈响应
   - touchB 的滚动操作不受 touchA 影响

---

### 交互流程图

```
touchA（在圆圈 #5 上）           touchB（在空白区域）
      ↓                              ↓
 锁定圆圈索引 #5                  记录初始Y坐标
      ↓                              ↓
 持续输出日志                    手指上下移动
 "圆圈 #5 被响应"                     ↓
      ↓                        计算 deltaY
 不参与滚动计算  ←────┐              ↓
                       │         滚动列表
 圆圈随列表移动 ←──────┘              ↓
      ↓                         contentOffset 更新
 touchA 位置不变                       ↓
 但仍由圆圈 #5 响应               列表上下移动
      ↓                              ↓
 手指离开屏幕                    手指离开屏幕
      ↓                              ↓
 解除锁定                        清除状态
```

---

## 🎯 设计思路

### 1. 核心问题识别

需要解决三个关键问题：

#### 问题 1：如何追踪多个触摸点？

**答案**：使用字典存储每个触摸点的状态

```swift
private var touchStates: [UITouch: TouchState] = [:]
```

**原理**：
- `UITouch` 对象在触摸生命周期内保持不变
- 可以安全地作为字典 Key
- 系统自动管理其生命周期

---

#### 问题 2：如何"锁定"圆圈？

**答案**：在 `touchesBegan` 时记录圆圈索引，之后不再改变

```swift
struct TouchState {
    var lockedCircleIndex: Int?  // 锁定的圆圈索引（一旦设置就不变）
    var lastY: CGFloat           // 上一次的Y坐标（用于计算滚动）
}
```

**关键理解**：
- ✅ 锁定的是**记录的索引**，不是**屏幕坐标**
- ✅ 列表滚动不影响记录索引
- ✅ 只要 touchA 不结束，就一直响应同一个记录（即使圆圈移出屏幕）

---

#### 问题 3：如何只用非圆圈触摸点滚动？

**答案**：在 `touchesMoved` 中过滤

```swift
// 只计算没有锁定圆圈的触摸点的 deltaY
let scrollableTouches = touches.filter { 
    touchStates[$0]?.lockedCircleIndex == nil 
}

// 使用第一个可滚动触摸点计算滚动距离
if let touch = scrollableTouches.first {
    // 计算并应用滚动
}
```

---

## 🏗️ 数据结构设计

### TouchState 结构

```swift
// 文件: Thread_Ver_0/EventMap/EventList.swift
// 类: EventListDrawView (iOS)

/// 记录单个触摸点的状态
private struct TouchState {
    /// 如果触摸点在圆圈上，记录圆圈的索引（records 数组的索引）
    /// 一旦设置就不再改变，直到触摸结束
    var lockedCircleIndex: Int?
    
    /// 上一次触摸的Y坐标，用于计算滚动距离
    var lastY: CGFloat
    
    /// 便捷属性：判断是否锁定了圆圈
    var isLocked: Bool {
        return lockedCircleIndex != nil
    }
}
```

---

### 状态字典

```swift
// 文件: Thread_Ver_0/EventMap/EventList.swift
// 类: EventListDrawView (iOS)

/// 记录所有活跃触摸点的状态
/// Key: UITouch 对象（系统提供，保持不变）
/// Value: TouchState 结构
private var touchStates: [UITouch: TouchState] = [:]
```

**设计优点**：
- ✅ 每个触摸点独立管理
- ✅ 自动支持任意数量的触摸点
- ✅ 触摸结束时自动清理

---

## 📝 实现流程

### 1. touchesBegan（触摸开始）

#### 伪代码

```swift
override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
        let location = touch.location(in: self)
        
        // 检测触摸位置是否在某个圆圈上
        if let circleIndex = checkCircleTap(at: location) {
            // 情况 A：在圆圈上 → 锁定圆圈
            touchStates[touch] = TouchState(
                lockedCircleIndex: circleIndex,
                lastY: location.y
            )
            
            // 获取记录信息
            let record = records[circleIndex]
            
            // 输出日志
            Debugger.success("🎯 [触摸开始-圆圈] 索引: #\(circleIndex)")
            Debugger.log("🎯    → 记录类型: \(record.type.rawValue)")
            Debugger.log("🎯    → 记录内容: \(record.detail.prefix(30))...")
            Debugger.log("🎯    → 触摸位置: (\(String(format: "%.1f", location.x)), \(String(format: "%.1f", location.y)))")
            Debugger.log("🎯    → 状态: 圆圈已锁定，不参与滚动")
            
        } else {
            // 情况 B：不在圆圈上 → 普通触摸点
            touchStates[touch] = TouchState(
                lockedCircleIndex: nil,
                lastY: location.y
            )
            
            Debugger.log("📱 [触摸开始-空白] 位置: (\(String(format: "%.1f", location.x)), \(String(format: "%.1f", location.y)))")
        }
    }
}
```

---

#### 状态示例

**场景**：用户同时按下两个手指

```swift
// touchA 在圆圈 #5 上（位置 100, 200）
touchStates[touchA] = TouchState(
    lockedCircleIndex: 5,
    lastY: 200
)

// touchB 在空白区域（位置 200, 300）
touchStates[touchB] = TouchState(
    lockedCircleIndex: nil,
    lastY: 300
)

// 此时字典状态：
touchStates = {
    touchA: TouchState(lockedCircleIndex: 5, lastY: 200),
    touchB: TouchState(lockedCircleIndex: nil, lastY: 300)
}
```

---

### 2. touchesMoved（触摸移动）

#### 伪代码

```swift
override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    // ========== 第一步：处理锁定了圆圈的触摸点 ==========
    for touch in touches {
        guard let state = touchStates[touch] else { continue }
        
        if let circleIndex = state.lockedCircleIndex {
            // 触摸点锁定了圆圈
            let currentLocation = touch.location(in: self)
            
            // 输出持续响应日志
            Debugger.log("🎯 [圆圈持续响应] 索引: #\(circleIndex)")
            Debugger.log("🎯    → 当前触摸位置: (\(String(format: "%.1f", currentLocation.x)), \(String(format: "%.1f", currentLocation.y)))")
            
            // 更新 lastY（虽然不参与滚动，但保持状态同步）
            var updatedState = state
            updatedState.lastY = currentLocation.y
            touchStates[touch] = updatedState
            
            // 不参与后续的滚动计算
        }
    }
    
    // ========== 第二步：过滤出可滚动的触摸点 ==========
    let scrollableTouches = touches.filter { 
        touchStates[$0]?.lockedCircleIndex == nil 
    }
    
    // ========== 第三步：检查是否有可滚动的触摸点 ==========
    if scrollableTouches.isEmpty {
        // 所有触摸点都锁定了圆圈 → 不滚动
        Debugger.log("📱 [滚动] 所有触摸点都锁定了圆圈，列表不滚动")
        return
    }
    
    // ========== 第四步：使用第一个可滚动触摸点计算滚动 ==========
    guard let touch = scrollableTouches.first else { return }
    guard var state = touchStates[touch] else { return }
    
    let currentY = touch.location(in: self).y
    let deltaY = currentY - state.lastY
    
    // 如果变化量为0，不处理
    if deltaY == 0 {
        return
    }
    
    // 记录原始输入
    let inputDirection = deltaY > 0 ? "向下↓" : "向上↑"
    Debugger.log("📱 [触摸移动-滚动] 输入: \(inputDirection), deltaY=\(String(format: "%.1f", deltaY))")
    
    // 更新 contentOffset
    let oldOffset = contentOffset
    contentOffset -= deltaY * scrollMultiplier
    let newOffset = contentOffset
    
    // 输出滚动日志（简化版）
    if newOffset != oldOffset {
        let offsetChange = newOffset - oldOffset
        Debugger.log("📱   → contentOffset: \(String(format: "%.1f", oldOffset)) → \(String(format: "%.1f", newOffset))")
    }
    
    // 更新触摸状态
    state.lastY = currentY
    touchStates[touch] = state
}
```

---

#### 执行流程示例

**场景**：touchA 锁定圆圈 #5，touchB 在空白区域上下移动

```
第1帧：touchB 移动（deltaY = -10）
  ├─ touchA（锁定 #5）
  │   └─ 输出："🎯 圆圈 #5 持续响应"
  │   └─ 不参与滚动
  │
  ├─ scrollableTouches = [touchB]
  ├─ 计算 deltaY = -10
  ├─ contentOffset += 10
  └─ 列表向上滚动
      ↓
  圆圈 #5 随列表向上移动
      ↓
  但 touchA 仍然响应圆圈 #5

第2帧：touchB 继续移动（deltaY = -5）
  ├─ touchA（锁定 #5）
  │   └─ 输出："🎯 圆圈 #5 持续响应"
  │
  ├─ scrollableTouches = [touchB]
  ├─ 计算 deltaY = -5
  ├─ contentOffset += 5
  └─ 列表继续向上滚动
```

---

### 3. touchesEnded（触摸结束）

#### 伪代码

```swift
override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
        if let state = touchStates[touch] {
            if let circleIndex = state.lockedCircleIndex {
                // 锁定了圆圈的触摸点结束
                Debugger.log("🎯 [触摸结束-圆圈] 索引: #\(circleIndex)，解除锁定")
            } else {
                // 普通触摸点结束
                Debugger.log("📱 [触摸结束-空白] 触摸点已移除")
            }
            
            // 清除状态
            touchStates.removeValue(forKey: touch)
        }
    }
}
```

---

### 4. touchesCancelled（触摸取消）

#### 伪代码

```swift
override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
    // 系统中断（如来电、通知）
    for touch in touches {
        if let state = touchStates[touch] {
            if let circleIndex = state.lockedCircleIndex {
                Debugger.log("🎯 [触摸取消-圆圈] 索引: #\(circleIndex)，解除锁定")
            }
            
            // 清除状态
            touchStates.removeValue(forKey: touch)
        }
    }
}
```

---

## 📊 状态转换图

### 完整的多点触摸流程

```
=== 初始状态 ===
touchStates = {}

          ↓

=== touchA 开始（在圆圈 #5 上）===
touchStates = {
    touchA: TouchState(lockedCircleIndex: 5, lastY: 100)
}
日志："🎯 触摸开始-圆圈 #5"

          ↓

=== touchB 开始（在空白处）===
touchStates = {
    touchA: TouchState(lockedCircleIndex: 5, lastY: 100),
    touchB: TouchState(lockedCircleIndex: nil, lastY: 200)
}
日志："📱 触摸开始-空白"

          ↓

=== touchB 移动（deltaY = -10）===
touchStates = {
    touchA: TouchState(lockedCircleIndex: 5, lastY: 100),  // 不变
    touchB: TouchState(lockedCircleIndex: nil, lastY: 190)  // 更新
}
日志：
  "🎯 圆圈 #5 持续响应"
  "📱 触摸移动-滚动，deltaY=-10"
  "📱 contentOffset: 0 → 10"
效果：列表向上滚动 10px，圆圈 #5 随之移动

          ↓

=== touchA 移动（位置从 100 → 105）===
touchStates = {
    touchA: TouchState(lockedCircleIndex: 5, lastY: 105),  // 更新lastY
    touchB: TouchState(lockedCircleIndex: nil, lastY: 190)
}
日志："🎯 圆圈 #5 持续响应"
效果：仅输出日志，不影响滚动

          ↓

=== touchA 结束 ===
touchStates = {
    touchB: TouchState(lockedCircleIndex: nil, lastY: 190)
}
日志："🎯 触摸结束-圆圈 #5，解除锁定"

          ↓

=== touchB 结束 ===
touchStates = {}
日志："📱 触摸结束-空白"

          ↓

=== 返回初始状态 ===
```

---

## 🎯 关键技术点

### 技术点 1：UITouch 作为字典 Key

```swift
private var touchStates: [UITouch: TouchState] = [:]
```

**为什么可行**？

1. **唯一性**：
   - 每个手指产生一个独立的 `UITouch` 对象
   - 在触摸生命周期内，对象引用保持不变

2. **可哈希**：
   - `UITouch` 实现了 `Hashable` 协议
   - 可以作为字典 Key

3. **自动管理**：
   - 系统负责创建和销毁 `UITouch` 对象
   - 我们只需要在 `touchesEnded`/`Cancelled` 中清理字典

---

### 技术点 2：圆圈锁定的本质

```swift
// touchesBegan 时
if let circleIndex = checkCircleTap(at: location) {
    state.lockedCircleIndex = circleIndex  // 锁定索引
}

// touchesMoved 时（即使列表滚动了）
if let circleIndex = state.lockedCircleIndex {
    // 仍然响应索引 #5 的记录
    // 不需要重新检测位置
}
```

**关键理解**：

1. **锁定的是索引，不是坐标**：
   ```
   锁定的是：records[5]（第6条记录）
   不是：屏幕坐标 (100, 200)
   ```

2. **列表滚动不影响索引**：
   ```
   列表向上滚动 100px
     → records[5] 仍然是同一条记录
     → 只是它在屏幕上的Y坐标变了
   ```

3. **即使移出屏幕也继续响应**：
   ```
   圆圈 #5 滚动到屏幕外
     → touchA 仍然锁定 records[5]
     → 继续输出日志
   ```

---

### 技术点 3：多点滚动策略

#### 策略 A：使用第一个可滚动触摸点（推荐）✅

```swift
if let touch = scrollableTouches.first {
    // 只用第一个
    let deltaY = calculateDelta(touch)
    contentOffset -= deltaY
}
```

**优点**：
- ✅ 实现简单
- ✅ 性能最好
- ✅ 行为可预测

**缺点**：
- ⚠️ 如果有多个可滚动触摸点，只响应第一个

---

#### 策略 B：平均所有可滚动触摸点

```swift
let totalDelta = scrollableTouches
    .map { calculateDelta($0) }
    .reduce(0, +)
    
let avgDelta = totalDelta / CGFloat(scrollableTouches.count)
contentOffset -= avgDelta
```

**优点**：
- ✅ 多个手指滚动时更平滑

**缺点**：
- ⚠️ 计算开销更大
- ⚠️ 行为可能不直观（两个手指反向移动时）

---

#### 策略 C：最大移动的触摸点

```swift
if let maxDelta = scrollableTouches
    .map { calculateDelta($0) }
    .max(by: { abs($0) < abs($1) }) {
    contentOffset -= maxDelta
}
```

**优点**：
- ✅ 响应最激进的滚动操作

**缺点**：
- ⚠️ 可能导致意外的快速滚动

---

**推荐**：策略 A（第一个可滚动触摸点）

---

## 🔄 边界情况处理

### 场景 1：两个触摸点都在圆圈上

```swift
// touchA 在圆圈 #5
touchStates[touchA] = TouchState(lockedCircleIndex: 5, lastY: 100)

// touchB 在圆圈 #3
touchStates[touchB] = TouchState(lockedCircleIndex: 3, lastY: 200)

// touchesMoved 时
scrollableTouches = []  // 空数组

// 结果：列表不滚动 ✅
```

**日志输出**：
```
🎯 圆圈 #5 持续响应
🎯 圆圈 #3 持续响应
📱 所有触摸点都锁定了圆圈，列表不滚动
```

---

### 场景 2：touchA 在圆圈，然后 touchB 开始（在空白处）

```swift
// 初始状态
touchStates = {
    touchA: TouchState(lockedCircleIndex: 5, lastY: 100)
}

// touchB 开始
touchStates = {
    touchA: TouchState(lockedCircleIndex: 5, lastY: 100),
    touchB: TouchState(lockedCircleIndex: nil, lastY: 200)
}

// touchB 移动时
scrollableTouches = [touchB]

// 结果：列表可以滚动 ✅
```

---

### 场景 3：touchA 在空白，然后移动到圆圈位置

```swift
// touchA 开始时未锁定
touchStates[touchA] = TouchState(lockedCircleIndex: nil, lastY: 100)

// touchA 移动到圆圈上方
// 问题：要不要动态锁定？
```

**建议**：不动态锁定

**原因**：
1. 保持行为一致性：只在 `touchesBegan` 时锁定
2. 避免复杂性：中途改变锁定状态会导致逻辑混乱
3. 用户预期：用户按下时在空白处，预期是滚动而非响应圆圈

**实现**：
```swift
// touchesMoved 中不再调用 checkCircleTap
// 只在 touchesBegan 时检测一次
```

---

### 场景 4：列表滚动导致圆圈移出屏幕

```swift
// touchA 锁定了圆圈 #5（位于列表顶部）
// touchB 滚动列表（向上滚动很多）
// 圆圈 #5 滚动到屏幕外（上方）

// 问题：touchA 还要响应吗？
```

**建议**：继续响应

**原因**：
1. 逻辑一致性：锁定就是锁定，与可见性无关
2. 实现简单：不需要检测可见性
3. 用户理解：用户知道自己按住的是哪个圆圈

**实现**：
```swift
// touchesMoved 中
if let circleIndex = state.lockedCircleIndex {
    // 继续输出日志，即使圆圈不可见
    Debugger.log("🎯 圆圈 #\(circleIndex) 持续响应")
    
    // 可选：添加可见性提示
    if isCircleVisible(circleIndex) {
        Debugger.log("🎯    → 状态: 可见")
    } else {
        Debugger.log("🎯    → 状态: 不可见（已滚动出屏幕）")
    }
}
```

---

### 场景 5：触摸取消（系统中断）

```swift
// 来电、通知等导致触摸取消
override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
        // 清理所有相关状态
        touchStates.removeValue(forKey: touch)
    }
}
```

**重要性**：
- ✅ 必须实现，否则会有残留状态
- ✅ 与 `touchesEnded` 使用相同的清理逻辑

---

## 📝 完整代码结构

### 变量声明

```swift
// 文件: Thread_Ver_0/EventMap/EventList.swift
// 类: EventListDrawView (iOS)

/// 触摸点状态结构
private struct TouchState {
    var lockedCircleIndex: Int?
    var lastY: CGFloat
    
    var isLocked: Bool {
        return lockedCircleIndex != nil
    }
}

/// 所有活跃触摸点的状态字典
private var touchStates: [UITouch: TouchState] = [:]
```

---

### 方法实现顺序

```swift
// MARK: - 触摸事件处理

override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    // 1. 遍历所有新触摸点
    // 2. 检测是否在圆圈上
    // 3. 创建并存储 TouchState
}

override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    // 1. 处理锁定了圆圈的触摸点（输出日志）
    // 2. 过滤出可滚动的触摸点
    // 3. 使用第一个可滚动触摸点计算滚动
    // 4. 更新 contentOffset
    // 5. 更新 touchStates
}

override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    // 1. 清理结束的触摸点状态
    // 2. 输出日志
}

override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
    // 1. 清理取消的触摸点状态
    // 2. 输出日志
}

// MARK: - 辅助方法

/// 检测点击位置是否在某个圆圈上（已存在）
private func checkCircleTap(at point: CGPoint) -> Int? {
    // 现有实现
}

/// （可选）检测圆圈是否在可见区域
private func isCircleVisible(_ index: Int) -> Bool {
    // 计算圆圈位置，判断是否在 bounds 内
}
```

---

## 🎯 实现优先级

### P0：必须实现 ⭐⭐⭐⭐⭐

1. **TouchState 结构**
   - `lockedCircleIndex`
   - `lastY`

2. **touchStates 字典**
   - 声明和初始化

3. **touchesBegan 实现**
   - 检测圆圈点击
   - 创建并存储状态

4. **touchesMoved 实现**
   - 处理锁定圆圈的触摸（输出日志）
   - 过滤可滚动触摸点
   - 计算滚动

5. **touchesEnded 实现**
   - 清理状态

6. **touchesCancelled 实现**
   - 清理状态

---

### P1：应该实现 ⭐⭐⭐⭐

1. **详细的调试日志**
   - 触摸开始/结束
   - 圆圈锁定/解锁
   - 滚动计算

2. **状态同步**
   - 锁定圆圈的触摸点也更新 `lastY`

---

### P2：可选实现 ⭐⭐⭐

1. **可见性检测**
   - `isCircleVisible()` 方法
   - 在日志中提示圆圈是否可见

2. **多点滚动高级策略**
   - 平均多个触摸点
   - 使用最大移动量

3. **性能优化**
   - 减少不必要的日志输出
   - 优化字典访问

---

## ✅ 验证测试

### 测试场景 1：单点触摸圆圈

**步骤**：
1. 触摸圆圈 #5
2. 移动手指
3. 释放

**预期**：
- ✅ 日志："🎯 触摸开始-圆圈 #5"
- ✅ 移动时持续输出："🎯 圆圈 #5 持续响应"
- ✅ 列表不滚动
- ✅ 释放时："🎯 触摸结束-圆圈 #5"

---

### 测试场景 2：单点触摸空白

**步骤**：
1. 触摸空白区域
2. 上下移动
3. 释放

**预期**：
- ✅ 日志："📱 触摸开始-空白"
- ✅ 移动时："📱 触摸移动-滚动"
- ✅ 列表滚动
- ✅ 释放时："📱 触摸结束-空白"

---

### 测试场景 3：多点触摸（圆圈 + 空白）⭐

**步骤**：
1. touchA 触摸圆圈 #5
2. touchB 触摸空白区域
3. touchB 上下移动
4. 观察：圆圈 #5 随列表移动
5. touchA 轻微移动
6. 先释放 touchA
7. 再释放 touchB

**预期**：
- ✅ touchA："🎯 触摸开始-圆圈 #5"
- ✅ touchB："📱 触摸开始-空白"
- ✅ touchB 移动时：列表滚动，同时输出 "🎯 圆圈 #5 持续响应"
- ✅ touchA 移动时：只输出日志，不影响滚动
- ✅ touchA 释放："🎯 触摸结束-圆圈 #5"
- ✅ touchB 继续可以滚动
- ✅ touchB 释放："📱 触摸结束-空白"

---

### 测试场景 4：多点都在圆圈

**步骤**：
1. touchA 触摸圆圈 #5
2. touchB 触摸圆圈 #3
3. 移动任意手指

**预期**：
- ✅ 两个都锁定
- ✅ 日志："🎯 圆圈 #5 持续响应"
- ✅ 日志："🎯 圆圈 #3 持续响应"
- ✅ 日志："📱 所有触摸点都锁定了圆圈，列表不滚动"
- ✅ 列表不滚动

---

### 测试场景 5：圆圈滚出屏幕

**步骤**：
1. touchA 触摸圆圈 #2（靠近顶部）
2. touchB 触摸空白区域
3. touchB 向上滚动很多，使圆圈 #2 移出屏幕上方
4. touchA 轻微移动

**预期**：
- ✅ 列表滚动
- ✅ 圆圈 #2 移出屏幕
- ✅ touchA 移动时仍输出："🎯 圆圈 #2 持续响应"
- ✅ 可选：日志提示 "状态: 不可见"

---

## 🎉 总结

### 设计核心

1. **字典追踪**：每个触摸点独立管理状态
   ```swift
   [UITouch: TouchState]
   ```

2. **索引锁定**：在 `touchesBegan` 时锁定记录索引，不再改变
   ```swift
   lockedCircleIndex = 5  // 锁定 records[5]
   ```

3. **分离处理**：锁定的响应日志，未锁定的滚动列表
   ```swift
   if state.isLocked {
       // 输出日志
   } else {
       // 计算滚动
   }
   ```

4. **状态清理**：触摸结束时移除字典条目
   ```swift
   touchStates.removeValue(forKey: touch)
   ```

---

### 关键优势

1. ✅ **完美支持多点触摸**：任意数量的触摸点
2. ✅ **逻辑清晰**：每个触摸点独立处理
3. ✅ **性能优良**：字典查找 O(1)
4. ✅ **易于扩展**：可以添加更多状态信息
5. ✅ **行为可预测**：锁定关系一旦建立就不变

---

### 实现要点

1. **不要动态改变锁定**：只在 `touchesBegan` 时检测
2. **锁定的是索引不是坐标**：列表滚动不影响锁定关系
3. **使用第一个可滚动触摸点**：简单且高效
4. **必须实现 touchesCancelled**：避免状态残留
5. **详细的调试日志**：便于调试和理解行为

---

这个设计完美支持你描述的多点触摸场景！准备好开始实现了吗？

