# EdgeStore: 绿圈连线命中时写入 edgeStore1.txt（iOS）

- 时间: 2025-11-12 10:59:37
- 影响文件: 
  - `Thread_Ver_0/EdgeStore.swift`
  - `Thread_Ver_0/EventMap/EventList.swift`
- 目标: 当绿色连线在抬手时命中另一行绿色圆圈，将边信息 Edge 以 JSON 数组方式持久化到选中文件夹的 `edgeStore1.txt`

## 改动概览
- 新增 Edge 写入器 `EdgeFileWriter`，封装基于已选文件夹（`Config.shared.selectedFolderPath` + bookmark）的安全写入逻辑。
- 在 iOS 自绘列表 `EventListDrawView` 的触摸结束逻辑中，检测“绿圈连线命中”，创建 `Edge` 并调用写入器追加到 `edgeStore1.txt`。
- 添加清晰的 Debug 日志：命中提示、Edge JSON、写入成功/失败等。

## 关键代码片段

```swift
// File: Thread_Ver_0/EdgeStore.swift
// Function: EdgeFileWriter.appendEdgeToFolderStore(_ edge: Edge)
// Purpose: 将一条 Edge 追加写入到选中文件夹的 edgeStore1.txt（JSON 数组）
import Foundation

class EdgeFileWriter {
    enum EdgeError: LocalizedError {
        case encodingFailed
        case writeFailed(Error)
        case noFolderSelected
        case noFolderURL
        var errorDescription: String? {
            switch self {
            case .encodingFailed: return "无法编码 Edge 为 JSON"
            case .writeFailed(let e): return "写入 edgeStore1.txt 失败: \(e.localizedDescription)"
            case .noFolderSelected: return "未选择文件夹"
            case .noFolderURL: return "无法获取文件夹访问URL"
            }
        }
    }

    @discardableResult
    static func appendEdgeToFolderStore(_ edge: Edge) -> Result<Void, EdgeError> {
        guard let _ = Config.shared.selectedFolderPath else {
            Debugger.error("📁 未选择文件夹，跳过写入 edgeStore1.txt")
            return .failure(.noFolderSelected)
        }
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            Debugger.error("📁 无法获取文件夹URL（edgeStore1.txt）")
            return .failure(.noFolderURL)
        }
        Debugger.log("📁 Edge 目标文件夹URL: \(folderURL.path)")

        let didStart = folderURL.startAccessingSecurityScopedResource()
        defer { if didStart { folderURL.stopAccessingSecurityScopedResource() } }

        let fileURL = folderURL.appendingPathComponent("edgeStore1.txt")
        Debugger.log("📁 Edge 文件: \(fileURL.path)")

        do {
            var edges: [Edge] = []
            let fm = FileManager.default
            if fm.fileExists(atPath: fileURL.path) {
                let content = try String(contentsOf: fileURL, encoding: .utf8)
                if let data = content.data(using: .utf8), !content.isEmpty {
                    edges = try JSONDecoder().decode([Edge].self, from: data)
                    Debugger.log("📁 现有 Edge 数量: \(edges.count)")
                }
            } else {
                Debugger.log("📁 edgeStore1.txt 不存在，将创建新文件")
            }

            edges.append(edge)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(edges)
            guard let json = String(data: data, encoding: .utf8) else { return .failure(.encodingFailed) }

            try json.write(to: fileURL, atomically: true, encoding: .utf8)
            Debugger.success("💾 ✅ Edge 写入 edgeStore1.txt 成功 (共 \(edges.count))")
            return .success(())
        } catch {
            Debugger.error("💾 Edge 写入失败: \(error.localizedDescription)")
            Debugger.error("💾 错误详情: \(error)")
            return .failure(.writeFailed(error))
        }
    }
}
```

```swift
// File: Thread_Ver_0/EventMap/EventList.swift
// Function: touchesEnded(_:with:)
// Purpose: 绿圈连线抬手时，若命中另一行的绿色圆圈则创建 Edge 并写入 edgeStore1.txt
override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
        guard let responder = touchResponders[touch] else { continue }
        responder.handleEnd(touch: touch)
        if let circleResponder = responder as? CircleResponder {
            // 在移除连线状态前，检查是否命中另一行绿圈
            if let state = circleLineStates[touch] {
                let endPoint = state.touchPoint
                if let hitIndex = circleIndexAt(point: endPoint), hitIndex != state.circleIndex {
                    Debugger.log("🟡 [连线结束命中] 行: #\(hitIndex)")
                    let src = state.circleIndex
                    if src >= 0, src < records.count, hitIndex >= 0, hitIndex < records.count {
                        let edge = Edge(source: records[src], target: records[hitIndex])
                        if let json = edge.toJSONString() { Debugger.log("🟩 Edge: \(json)") }
                        let result = EdgeFileWriter.appendEdgeToFolderStore(edge)
                        switch result {
                        case .success:
                            Debugger.success("🟩💾 Edge 已写入 edgeStore1.txt: #\(src) → #\(hitIndex)")
                        case .failure(let err):
                            Debugger.error("🟩💾 Edge 写入失败: \(err.localizedDescription)")
                        }
                    }
                } else {
                    Debugger.log("🟡 [连线结束]")
                }
            } else {
                Debugger.log("🟡 [连线结束]")
            }
            removeLineState(for: touch)
            // 其余连线计数与锚定栈维护代码略
        }
        touchResponders.removeValue(forKey: touch)
    }
}
```

## 日志验证
- 命中时输出：
  - `🟡 [连线结束命中] 行: #<index>`
  - `🟩 Edge: { ... }`
  - `🟩💾 Edge 已写入 edgeStore1.txt: #<src> → #<dst>`
- 写入器输出：
  - `📁 Edge 目标文件夹URL: ...`
  - `📁 Edge 文件: .../edgeStore1.txt`
  - `💾 ✅ Edge 写入 edgeStore1.txt 成功 (共 N)`

## 使用前提
- 需在“文件”页先选择存储的文件夹（`Config.shared.selectedFolderPath` 存在且 bookmark 可解析）。

## 后续可选
- 将写入放入后台队列，避免主线程 I/O 抖动。
- 同步实现 macOS 版本（`EventListDrawViewMac`）的命中与写入逻辑。

