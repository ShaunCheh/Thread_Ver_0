20260129_152001

## 背景 / 现象

在 `EventList` 将列表升级为可缩放画板后（`EventListCamera(scale, offset)` 持久化），出现了可复现问题：

- 缩放到很小（例如 `scale≈0.3098`），离开“列表”tab，再切回“列表”tab
- **列表从原本居中变为靠左**，并且会“持续靠左”（因为错误 offset 被写入持久化）

对应的关键证据日志（节选）显示：外部下发 camera 时 `boundsW=0`，随后 X clamp 把 `offsetX` 夹成 `0` 并触发回写：

```text
🔍 [EventList.swift:834] setCameraFromExternal(_:animated:) - 📷 setCameraFromExternal(iOS) | animated=false | input scale=0.3098 offset=(-490.24, 0.00) | targetScale=0.3098 | customW=-1.0 boundsW=0.0
🔍 [EventList.swift:504] clampOffsetsToBounds() - 📷 clampOffsetsToBounds(iOS) | branch=clamp | customW=-1.0 boundsW=0.0 viewportW=0.0 worldW=0.0 | scale=0.3098 | offsetX -490.24→0.00
🔍 [EventList.swift:858] setCameraFromExternal(_:animated:) - 📷 onCameraChanged(iOS) | source=externalApply(non-animated) | scale=0.3098 offset=(0.00, 0.00) | boundsW=0.0
```

## 根因（简述）

`setCameraFromExternal(animated: false)` 在视图 **viewport 尚未就绪（`bounds.width==0` / `viewportW==0`）** 的生命周期窗口里执行时，会调用 `clampOffsetsToBounds()`。

而 `clampOffsetsToBounds()` 的 X 计算依赖 `viewportW`。当 `viewportW==0` 时：

- `viewportWorldW = viewportW / scale == 0`
- `contentWorldW = viewportW == 0`
- X clamp 区间退化为 `[0, 0]`
- 导致任何负的“居中 offsetX”（例如 `-490.24`）都被夹成 `0`

随后 `onCameraChanged` 把错误 camera 回写到 SwiftUI / `@AppStorage`，形成“状态污染”，下次进入页面仍使用 `offsetX=0`，表现为“持续靠左”。

## 本次修复目标（方案A）

**从根因上修复**：建立硬约束——“只有在 viewport 有效尺寸时才能 apply 外部 camera / 执行 X clamp / 触发回写”。

具体策略：

- **viewport 就绪门闸**：新增 `isViewportReady()`（width/height > 1）
- **延迟应用队列**：viewport 未就绪时把外部 camera 缓存在 `pendingExternalCamera`，等待 layout 后回放
- **X clamp guard**：`viewportW<=1` 时跳过 X clamp（避免把 offsetX 夹到 0）
- **阻断回写污染**：viewport 未就绪时不触发 `onCameraChanged`（因为不会 apply）

## 修改前（概念复原，便于对比）

> 说明：以下代码块用于“如实描述修改前的行为路径”，并非当前代码仓库中的现状，仅表达当时的关键逻辑。

```swift
// Thread_Ver_0/EventMap/EventList.swift :: EventListDrawView.setCameraFromExternal (before)
func setCameraFromExternal(_ camera: EventListCamera, animated: Bool) {
    let targetScale = clamp(camera.scale)
    zoomScale = targetScale
    contentOffsetX = camera.offset.x
    contentOffset = camera.offset.y
    clampOffsetsToBounds()     // viewportW==0 时会把 offsetX clamp 到 0
    onCameraChanged?(self.camera) // 回写，污染持久化
}
```

```swift
// Thread_Ver_0/EventMap/EventList.swift :: EventListDrawView.clampOffsetsToBounds (before)
private func clampOffsetsToBounds() {
    let viewportW = viewportScreenSize().width // customWidth ?? bounds.width
    let viewportWorldW = viewportW / zoomScale
    let contentWorldW = viewportW

    // viewportW==0 时：contentWorldW>=viewportWorldW 成立，maxX==0
    // => contentOffsetX 被 clamp 为 0
    contentOffsetX = clamp(contentOffsetX, 0...(contentWorldW - viewportWorldW))
}
```

## 修改后（当前仓库代码）

### iOS：`EventListDrawView`（viewport 门闸 + layout 回放 + X clamp guard）

- **文件**：`Thread_Ver_0/EventMap/EventList.swift`
- **类型/函数**：
  - `EventListDrawView.layoutSubviews()`
  - `EventListDrawView.setCameraFromExternal(_:animated:)`
  - `EventListDrawView.applyCamera(_:)`
  - `EventListDrawView.clampOffsetsToBounds()`

关键实现如下（节选）：

```392:567:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
    /// 方案A：当 viewport 尺寸未就绪（例如 bounds/width=0）时，外部 camera 不立即 apply，
    /// 而是缓存，等待 layout 后再 apply 一次，避免 clampOffsetsToBounds() 把 offsetX 夹成 0 并回写持久化。
    private var pendingExternalCamera: EventListCamera? = nil
    private var isApplyingDeferredExternalCamera: Bool = false
    ...
    private func isViewportReady() -> Bool {
        let s = viewportScreenSize()
        return s.width > 1 && s.height > 1
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        ...
        guard isViewportReady(), let cam = pendingExternalCamera else { return }
        pendingExternalCamera = nil
        ...
        setCameraFromExternal(cam, animated: false)
        ...
    }
    ...
    private func clampOffsetsToBounds() {
        ...
        // 方案A：viewportW 未就绪时不要做 X clamp（否则会把 offsetX 夹成 0，污染持久化）
        if viewportW <= 1 {
            branch = "skipX(viewportNotReady)"
        } else if contentWorldW >= viewportWorldW {
            ...
        } else {
            ...
        }
        ...
    }
```

以及外部 camera 下发与 apply 的“就绪门闸 + defer”：

```861:930:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
    /// 外部设置相机（例如 SwiftUI 复位/持久化恢复）
    func setCameraFromExternal(_ camera: EventListCamera, animated: Bool) {
        let targetScale = max(minZoomScale, min(maxZoomScale, camera.scale))
        let anchor = CGPoint(x: bounds.midX, y: bounds.midY)
        // 方案A：viewport 未就绪时不 apply，不 clamp，不回写；等待 layoutSubviews() 回放
        if !isViewportReady() {
            pendingExternalCamera = camera
            Debugger.log(
                "📷 deferExternalCamera(iOS) | reason=viewportNotReady | input scale=..."
            )
            return
        }
        ...
    }

    private func applyCamera(_ camera: EventListCamera) {
        // 方案A：viewport 未就绪时不 apply，不 clamp，不回写；等待 layoutSubviews() 回放
        if !isViewportReady() {
            pendingExternalCamera = camera
            Debugger.log(
                "📷 deferApplyCamera(iOS) | reason=viewportNotReady | input scale=..."
            )
            return
        }
        ...
    }
```

### macOS：`EventListDrawViewMac`（同一策略）

- **文件**：`Thread_Ver_0/EventMap/EventList.swift`
- **类型/函数**：
  - `EventListDrawViewMac.layout()`
  - `EventListDrawViewMac.setCameraFromExternal(_:animated:)`
  - `EventListDrawViewMac.applyCamera(_:)`
  - `EventListDrawViewMac.clampOffsetsToBounds()`

关键实现如下（节选）：

```2537:2706:/Users/shaun/Library/Mobile Documents/com~apple~CloudDocs/Develop/Thread_Ver_0/Thread_Ver_0/EventMap/EventList.swift
class EventListDrawViewMac: NSView {
    ...
    private var pendingExternalCamera: EventListCamera? = nil
    private var isApplyingDeferredExternalCamera: Bool = false
    ...
    private func isViewportReady() -> Bool {
        let s = viewportScreenSize()
        return s.width > 1 && s.height > 1
    }

    override func layout() {
        super.layout()
        ...
        guard isViewportReady(), let cam = pendingExternalCamera else { return }
        pendingExternalCamera = nil
        ...
        setCameraFromExternal(cam, animated: false)
        ...
    }

    private func clampOffsetsToBounds() {
        ...
        // 方案A：viewportW 未就绪时不要做 X clamp（否则会把 offsetX 夹成 0，污染持久化）
        if viewportW <= 1 {
            return
        }
        ...
    }

    func setCameraFromExternal(_ camera: EventListCamera, animated: Bool) {
        ...
        // 方案A：viewport 未就绪时不 apply，不 clamp，不回写；等待 layout() 回放
        if !isViewportReady() {
            pendingExternalCamera = camera
            Debugger.log("📷 deferExternalCamera(macOS) | reason=viewportNotReady | input scale=...")
            return
        }
        ...
    }

    private func applyCamera(_ camera: EventListCamera) {
        // 方案A：viewport 未就绪时不 apply，不 clamp，不回写；等待 layout() 回放
        if !isViewportReady() {
            pendingExternalCamera = camera
            Debugger.log("📷 deferApplyCamera(macOS) | reason=viewportNotReady | input scale=...")
            return
        }
        ...
    }
}
```

## 预期效果 / 验收点

- 复现路径（缩到最小 → 切走 tab → 切回）下：
  - 不再出现 `viewportW=0` 时 `offsetX ...→0.00` 的日志
  - 若 viewport 未就绪，应先看到 `📷 deferExternalCamera(...)`
  - viewport 就绪后应看到 `📷 applyDeferredExternalCamera(...)`，并保持之前的居中 `offsetX`（负值）

