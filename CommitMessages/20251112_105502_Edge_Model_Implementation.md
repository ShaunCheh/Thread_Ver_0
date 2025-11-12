# 20251112_105502 Edge 模型实现 / Edge Model Implementation

## 摘要 / Summary
本次改动在 `Record.swift` 中新增 `Edge` 结构体，用于表示两个 `Record` 之间的一条“连接/关系”。这是连线交互（在拖动绿色圈并在另一行绿色圈结束）后能够进行实际数据层关联的第一步。当前仅定义数据结构，尚未集成创建逻辑与持久化。
A new `Edge` struct was added to `Record.swift`, representing a lightweight connection between two `Record` items. This lays groundwork for turning the current link-end hit detection into actual data relationships. Only the data type was added—no storage or creation wiring yet.

## 设计目标 / Design Goals
- 轻量：不复制整个 `Record`，仅保存两端的 `uuid`。
- 可追踪：保存 `createdAt` 时间戳（格式 `yyyyMMdd_HHmmss`）方便调试与排序。
- 唯一性：使用内部 `id`（UUID）满足 SwiftUI `Identifiable` 与集合操作。
- 易序列化：`Codable` + `Hashable` 便于写入、去重、查找。
- 易扩展：后续可以添加方向性、标签、权重、颜色、注释等。
Lightweight (store only UUID endpoints), traceable (timestamp), uniquely identifiable (UUID id), serializable (Codable/Hashable), extensible (future metadata: direction, labels, weight, color, notes).

## 数据结构 / Data Structure
```swift
struct Edge: Codable, Hashable, Identifiable {
    let id: String              // 唯一标识 / unique identity
    let sourceUUID: String      // 发起连线的记录 / source record
    let targetUUID: String      // 连线命中的记录 / target record
    let createdAt: String       // 创建时间戳 / creation timestamp (yyyyMMdd_HHmmss)

    init(source: Record, target: Record, date: Date = Date()) {
        self.id = UUID().uuidString
        self.sourceUUID = source.uuid
        self.targetUUID = target.uuid
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        self.createdAt = formatter.string(from: date)
    }

    func toJSONString() -> String? { /* single-line JSON for logging */ }
}
```

## 数据契约 / Data Contract
- 输入（创建）：`source: Record`, `target: Record` (+ 可选 `date`)
- 输出：`Edge { id, sourceUUID, targetUUID, createdAt }`
- 错误模式：当前无错误分支（假设传入合法 `Record`）。后续可加入校验：不允许 `source == target`。
Inputs: two Records, optional Date. Output: Edge object. No current error path; can add validation later (e.g. disallow self-link).

## 示例 JSON / Example JSON
```json
{
  "id": "F3F0E0A7-1C5B-46CB-9D6C-6B4A6A7F5E4D",
  "sourceUUID": "2D7C...A1",
  "targetUUID": "9B11...3F",
  "createdAt": "20251112_105502"
}
```

## 集成路线 / Integration Roadmap
1. 触发创建：在 `EventList` 中连线结束且命中另一行绿色圈时创建 `Edge`。
2. 去重策略：
   - 无方向：规范化 `(minUUID, maxUUID)`；若已存在则忽略。
   - 有方向：允许同一对出现两个方向。
3. 存储：
   - 内存：`[Edge]` 或 `Set<Edge>`（若无方向 + 去重）。
   - 持久化：写入 `edges.json` 或追加到现有默认存储（与 `Record` 分开更清晰）。
4. 日志：创建时输出单行 JSON；删除（未来）亦输出。
5. 可视化：在 `EventListDrawView` 里根据行位置绘制连接线；悬浮/选中时高亮。
6. 交互增强：
   - 选中某条 Edge（点击线）。
   - 删除（长按或专用 UI）。
   - Edge 属性（颜色/标签）。
7. 协同数据：未来可建立 `preceding` 与 Edge 的互补；或统一为图结构。

## 未来扩展 / Future Extensions
| 功能 Feature              | 描述 Description                                  |
|---------------------------|---------------------------------------------------|
| Direction (有向)          | 添加 `isDirected` 或改存储结构                    |
| Metadata (元数据)         | 标签、权重、颜色、分组                            |
| Validation (校验)         | 禁止自环；限制最大连接数                          |
| Query APIs (查询)         | 获取某 Record 的所有相邻 Edge                     |
| Graph Ops (图操作)        | 拓扑排序、路径查找、聚类                          |
| Persistence Strategy      | 合并记录与边为单一文件或分离多文件                |
| Versioning (版本)         | Edge 变更历史、撤销/重做                          |

## 与当前交互的关系 / Relation To Current Interaction
- 现状：连线结束时仅日志“命中 行:#X”。
- 下一步：在命中时 `Edge(source: sourceRecord, target: targetRecord)` → 加入内存集合 → UI 重绘 → 日志输出。
- 锚定栈：顶层浮动不冲突；Edge 创建逻辑只依赖行索引/对应 `Record`。
Currently link-end only logs; next step is constructing Edge on hit, storing it, redrawing, and logging JSON. Anchor stack remains orthogonal.

## 风险与注意事项 / Risks & Considerations
- 自环（source == target）应该禁止或忽略。
- 爆炸式连接需 UI 限制（如行数过多时采用聚合显示）。
- 去重策略需及早确定，避免后期迁移复杂。
- 持久化文件同步（iCloud）需注意写入频率与合并冲突。
Self-links, explosion of edges, deduplication policy, persistence syncing conflicts.

## 后续建议 / Suggested Next Steps
- [ ] 在连线命中逻辑处注入 Edge 创建（需要访问 `Record` 列表）。
- [ ] 添加临时 `EdgeStore`（内存 + 简单写入）。
- [ ] 去重方案实现（无方向：排序 uuid；有方向：直接存）。
- [ ] 绘制基本连线（直线 / 曲线；性能评估）。
- [ ] 日志：`EdgeCreated {json}`。
- [ ] 简单查询：按 `sourceUUID` 过滤。

## 结论 / Conclusion
`Edge` 结构已就位，为记录间关系提供基础数据模型；后续通过命中检测与绘制集成，即可从“视觉连线”演化为“数据连接”。该模型保持最小必要字段，便于快速迭代。
The `Edge` struct establishes the minimal data layer for record-to-record links. With creation logic and visualization added, interaction will shift from purely visual gestures to persistent semantic connections.
