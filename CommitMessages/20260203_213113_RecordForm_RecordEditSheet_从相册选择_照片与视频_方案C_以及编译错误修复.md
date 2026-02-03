# 20260203_213113_RecordForm_RecordEditSheet_从相册选择_照片与视频_方案C_以及编译错误修复

本文记录“从相册选择照片或视频（方案C：视频缩略图先用占位符）”的实施过程，以及实施中出现的几处编译错误与修复。

## 需求回顾

- 在**底部第一个 tab（RecordForm）**里，“粘贴图片”旁边新增“从相册选择”，可选择**照片或视频**。
- 若选择**视频**：
  - 像照片一样落盘保存（写入 app 选择的文件夹目录中）
  - 点击预览时可**播放**
- **兼容**历史 `defaultStore1.txt` JSON：
  - 旧数据 `attachments: [String]`（只有图片ID）要能继续读取
  - 新增数据用新格式（对象数组）保存
- 方案C：视频**先不生成缩略图**，列表只展示**占位符**即可。

## 方案C总览（落地后的结构）

- **模型**：`Record.attachments` 从旧 `[String]?` 升级为新 `[AttachmentRef]?`，并实现**双形态解码**（旧 `[String]` / 新 `[AttachmentRef]`）。
- **存储**：
  - 图片：仍使用既有 `ImageAttachmentService`（`img/<id>.png`）
  - 视频：新增 `RecordFileWriter.saveVideo`（`vid/<id>.<ext>`），仅复制原件
- **UI**：
  - `RecordFormView` 与 `RecordEditSheet` 追加“从相册选择”（iOS15+ `PHPickerViewController`）
  - 预览：新增 `AttachmentPreviewSheet`（图片浏览 + 视频播放）
  - 视频缩略图：新增 `VideoAttachmentPlaceholderCell`（占位符）

## 1) 数据模型升级：AttachmentRef + 兼容旧 JSON

### 修改前（旧数据格式）

`Record.attachments` 是 `[String]?`，默认含义为“图片ID数组（yyyyMMdd_HHmmss）”，历史 `defaultStore1.txt` 会保存类似：

```json
// 旧：defaultStore1.txt（部分示例）
{
  "uuid": "...",
  "time": "20251119_210012",
  "type": "cue",
  "detail": "xxx",
  "attachments": ["20251119_211500","20251119_211501"]
}
```

### 修改后（新数据格式 + 双形态解码）

在 `Record.swift` 引入 `AttachmentRef` 与 `AttachmentKind`，并为 `Record` 实现自定义 `Codable`：

- 解码：优先按新 `[AttachmentRef]` 解码；失败则按旧 `[String]` 解码并映射为 `image/png`
- 编码：若该记录来自旧 JSON 且附件仍等价于旧图片列表，则继续写回旧 `[String]`；否则写新 `[AttachmentRef]`
- 提供兼容旧调用方的 `imageAttachmentIDs`（仅图片ID列表）

```swift
// Thread_Ver_0/Record.swift
// AttachmentKind + AttachmentRef + Record(自定义Codable)
enum AttachmentKind: String, Codable { case image, video }

struct AttachmentRef: Codable, Hashable, Identifiable {
    let kind: AttachmentKind
    let id: String
    let ext: String
    var debugKey: String { "\(kind.rawValue):\(id).\(ext)" }
}

struct Record: Codable, Identifiable {
    // 新：结构化附件
    let attachments: [AttachmentRef]?

    // 兼容旧 JSON：记录来自旧格式时保留旧附件数组，用于“读旧->写旧”
    private let legacyImageAttachmentIDs: [String]?

    init(from decoder: Decoder) throws {
        // 1) try decode [AttachmentRef]
        // 2) else decode [String] -> map to [.image(id:..., ext:"png")]
    }

    func encode(to encoder: Encoder) throws {
        // 若来自旧 JSON 且仍等价于旧图片列表 => 写旧 [String]
        // 否则 => 写新 [AttachmentRef]
    }

    // 兼容旧逻辑：仅图片ID
    var imageAttachmentIDs: [String] {
        (attachments ?? []).compactMap { $0.kind == .image ? $0.id : nil }
    }
}
```

新 JSON 形式（仅示例）：

```json
// 新：defaultStore1.txt（部分示例）
{
  "uuid": "...",
  "time": "20260203_213000",
  "type": "cue",
  "detail": "xxx",
  "attachments": [
    { "kind": "image", "id": "20260203_213001_0123", "ext": "png" },
    { "kind": "video", "id": "20260203_213010_0456", "ext": "mov" }
  ]
}
```

## 2) 新增视频落盘：vid/<id>.<ext>

在 `Record.swift` 的 `RecordFileWriter` 中新增：

- `saveVideo(from:timestamp:)`：将 `PHPicker` 给出的临时视频文件复制到 `vid/` 子目录
- `deleteVideo(id:ext:)`：删除视频文件

```swift
// Thread_Ver_0/Record.swift
// func RecordFileWriter.saveVideo(from:timestamp:)
static func saveVideo(from sourceURL: URL, timestamp: String) -> Result<AttachmentRef, RecordError> {
    // 1) 确认可访问文件夹（security-scope）
    // 2) 创建 vid/ 目录
    // 3) copyItem 到 vid/<timestamp>.<ext>
    // 4) return .video(id:timestamp, ext:ext)
}

// Thread_Ver_0/Record.swift
// func RecordFileWriter.deleteVideo(id:ext:)
static func deleteVideo(id: String, ext: String) -> Result<Void, RecordError> {
    // 删除 vid/<id>.<ext>
}
```

## 3) UI：RecordFormView 增加“从相册选择”，并支持附件预览（图片/视频）

### 修改前

- 只有“粘贴图片”
- 状态是 `@State private var imageAttachments: [String]`
- 预览是 `ImagePreviewSheet`（图片-only）

### 修改后

#### 3.1 入口按钮：在“粘贴图片”旁新增“从相册选择”

```swift
// Thread_Ver_0/RecordFormView.swift
// detailSection: 粘贴图片旁新增从相册选择（iOS）
Button(action: { isPhotoPickerPresented = true }) {
    HStack(spacing: 4) {
        Image(systemName: "photo.on.rectangle")
        Text("从相册选择")
    }
}
.sheet(isPresented: $isPhotoPickerPresented) {
    PhotoVideoPicker(selectionLimit: 0) { results in
        handlePickedFromPhotoLibrary(results: results)
    }
}
```

#### 3.2 从相册处理：图片->png->ImageAttachmentService；视频->copy->vid/

```swift
// Thread_Ver_0/RecordFormView.swift
// func handlePickedFromPhotoLibrary(results:)
private func handlePickedFromPhotoLibrary(results: [PHPickerResult]) {
    // 图片：loadDataRepresentation(UTType.image) -> pngData -> savePastedImage(img/<id>.png)
    // 视频：loadFileRepresentation(UTType.movie) -> RecordFileWriter.saveVideo(vid/<id>.<ext>)
    // attachments: [AttachmentRef]
}
```

#### 3.3 视频缩略图占位符（方案C）

```swift
// Thread_Ver_0/RecordFormView.swift
// struct VideoAttachmentPlaceholderCell
private struct VideoAttachmentPlaceholderCell: View {
    // 仅 UI 占位：视频 icon + “视频”
}
```

#### 3.4 预览：AttachmentPreviewSheet（图片浏览 + 视频播放）

```swift
// Thread_Ver_0/RecordFormView.swift
// struct AttachmentPreviewSheet
private struct AttachmentPreviewSheet: View {
    // 图片：img/<id>.png -> Image(uiImage:)
    // 视频：vid/<id>.<ext> -> VideoPlayer(player: AVPlayer(url:))
    // 预览期间持有 folderURL 的 security-scope，避免播放时读取失败
}
```

## 4) RecordEditSheet 同步新增“从相册选择”

同样在 `RecordEditSheet.swift` 中加入“从相册选择”按钮与处理逻辑：

```swift
// Thread_Ver_0/RecordEditSheet.swift
// Section("附件")：新增“从相册选择”
Button { isPhotoPickerPresented = true } label: { Text("从相册选择") }
.sheet(isPresented: $isPhotoPickerPresented) {
    PhotoVideoPicker(selectionLimit: 0) { results in
        handlePickedFromPhotoLibrary(results: results)
    }
}
```

并将编辑态附件数组从 `[String]` 改为 `[AttachmentRef]`，保存回 `Record` 时写入新 `attachments` 字段。

## 5) EventList 蓝圈保持“图片附件”语义（不计视频）

由于现有 EventList 的蓝圈回调是 `onImageCircleTap([String], Int)`（图片-only），本次保持语义不变：

- 统计与点击传参改用 `record.imageAttachmentIDs`
- 视频附件暂不在 EventList 蓝圈中体现

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 蓝圈判空与点击：使用 record.imageAttachmentIDs
let attachments = record.imageAttachmentIDs
guard !attachments.isEmpty else { continue }
```

```swift
// Thread_Ver_0/EventMap/CanvasUI/Components/EventListCanvasWorldList.swift
// 蓝圈数量：使用 record.imageAttachmentIDs（视频暂不计入）
let attachments = record.imageAttachmentIDs
if !attachments.isEmpty {
    // draw blue circle + count text
}
```

## 6) 编译错误与修复

### 6.1 EventList.swift: Cannot find type 'ImagePreviewItem' in scope

**现象**：`EventList` 内部 `@State private var previewImageItem: ImagePreviewItem?` 报找不到类型  
**根因**：之前 `ImagePreviewItem` 在别的文件里定义，本次改动后不再可见/被移除  
**修复**：在 `Thread_Ver_0/EventMap/EventList.swift` 顶部补齐 `ImagePreviewItem` 定义

```swift
// Thread_Ver_0/EventMap/EventList.swift
// struct ImagePreviewItem
struct ImagePreviewItem: Identifiable {
    let id: String
    let imageIds: [String]
    let index: Int
}
```

### 6.2 EventList.swift: Property must be declared fileprivate because its type uses a fileprivate type

**现象**：`EventListViewiOS` 的 `@Binding var previewImageItem: ImagePreviewItem?` 报访问级别错误  
**根因**：一开始把 `ImagePreviewItem` 设成了 `fileprivate`，但 `@Binding` 属性在同文件其它类型中引用它  
**修复**：将 `ImagePreviewItem` 提升为默认 `internal`（移除 `fileprivate`）

```swift
// Thread_Ver_0/EventMap/EventList.swift
// 原：fileprivate struct ImagePreviewItem ...
// 改：struct ImagePreviewItem ...
```

### 6.3 RecordEditSheet.swift: Unterminated string literal

**现象**：字符串插值里写了 `\"unknown\"`，导致编译器解析为未终止字符串  
**修复**：插值表达式中应使用普通 Swift 字符串字面量 `?? "unknown"`

```swift
// Thread_Ver_0/RecordEditSheet.swift
// 修复插值中错误转义
Debugger.error("🖼️ 相册选择：读取图片失败: \(error?.localizedDescription ?? "unknown")")
Debugger.error("🎞️ 相册选择：读取视频失败: \(error?.localizedDescription ?? "unknown")")
```

## 结论

- 方案C已落地：RecordForm/RecordEditSheet 支持相册选择照片与视频；视频落盘到 `vid/` 并在预览中可播放；视频缩略图暂用占位符。
- 历史 `defaultStore1.txt`（`attachments:[String]`）可继续读取；新数据可按结构化附件保存；并通过“读旧->写旧”策略避免无意迁移历史记录格式。

