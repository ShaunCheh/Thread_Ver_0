# 20260204_161514_EventList_圆圈装饰淡出_fadeEnd默认值从0.995调整到0.95

本文记录一次参数调整：将 `EventList` 中“缩放小于 100% 时圆圈装饰淡出/缩小”的 `fadeEnd` 默认值从 `0.995` 调整为 `0.95`，以延长淡出区间（让消失不那么“刚开始缩放就瞬间没了”）。

## 修改点

- **文件**：`Thread_Ver_0/EventMap/EventList.swift`
- **函数**：`eventListDecorVisibility(zoomScale:fadeEnd:)`
- **变更**：默认参数 `fadeEnd`：`0.995` → `0.95`

## 修改前

```swift
// Thread_Ver_0/EventMap/EventList.swift
// func eventListDecorVisibility(zoomScale:fadeEnd:)
/// 圆圈装饰可见度：1=完全显示，0=完全隐藏（用于“缩放<100% 时圆圈消失”）
/// - 当 zoomScale < 1.0：开始淡出并以圆心缩小
/// - fadeEnd: 缩小到该比例后认为完全消失（越接近 1.0，越“刚开始缩放就消失”）
fileprivate func eventListDecorVisibility(zoomScale: CGFloat, fadeEnd: CGFloat = 0.995) -> CGFloat {
    let fadeStart: CGFloat = 1.0
    let s = max(0.0001, zoomScale)
    if s >= fadeStart { return 1.0 }
    if s <= fadeEnd { return 0.0 }
    let t = (s - fadeEnd) / (fadeStart - fadeEnd) // 0..1
    let x = max(0.0, min(1.0, t))
    // smoothstep: 平滑淡出曲线（避免突兀）
    return x * x * (3 - 2 * x)
}
```

## 修改后

```swift
// Thread_Ver_0/EventMap/EventList.swift
// func eventListDecorVisibility(zoomScale:fadeEnd:)
/// 圆圈装饰可见度：1=完全显示，0=完全隐藏（用于“缩放<100% 时圆圈消失”）
/// - 当 zoomScale < 1.0：开始淡出并以圆心缩小
/// - fadeEnd: 缩小到该比例后认为完全消失（越接近 0，越“更晚才完全消失”）
fileprivate func eventListDecorVisibility(zoomScale: CGFloat, fadeEnd: CGFloat = 0.95) -> CGFloat {
    let fadeStart: CGFloat = 1.0
    let s = max(0.0001, zoomScale)
    if s >= fadeStart { return 1.0 }
    if s <= fadeEnd { return 0.0 }
    let t = (s - fadeEnd) / (fadeStart - fadeEnd) // 0..1
    let x = max(0.0, min(1.0, t))
    // smoothstep: 平滑淡出曲线（避免突兀）
    return x * x * (3 - 2 * x)
}
```

## 行为变化说明（如实）

- `fadeEnd` 越接近 `1.0`：淡出区间越窄（例如 `1.0 → 0.995` 只有 0.5% 的缩放区间），所以“刚开始缩放”就很快变为不可见。
- 将默认 `fadeEnd` 改为 `0.95` 后：淡出区间扩大为 `1.0 → 0.95`（5% 区间），圆圈会在更长的缩放区间内逐渐缩小/淡出，消失更平滑、没那么敏感。

