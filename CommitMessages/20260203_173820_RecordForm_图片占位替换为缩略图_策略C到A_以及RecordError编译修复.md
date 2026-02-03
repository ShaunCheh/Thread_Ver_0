# 20260203_173820_RecordForm_图片占位替换为缩略图_策略C到A_以及RecordError编译修复

> 时间戳来自系统命令：`date +"%Y%m%d_%H%M%S"`  
> 本文记录：把“记录表单（RecordFormView）”里粘贴图片后的**占位图标**替换为**真实图片缩略图（保持比例）**；并补齐“策略C→策略A”的基础设施；以及修复一次编译错误（`RecordError` 作用域）。

---

## 1. 需求/现象

### 1.1 修改前（问题）

- `RecordFormView` 的附件预览栏里，每张图片只显示一个灰色方块 + `photo` 图标，占位符不展示真实图片内容。

### 1.2 修改后（目标）

- `RecordFormView` 的附件预览栏里，每张图片显示为**真实缩略图**，并使用 **aspect-fit** 保持比例。
- 支持两种策略，并可运行时切换：
  - **方案C**（默认）：按需从原图 downsample（不落盘 thumb）
  - **方案A**：预生成并落盘 thumb（`img/thumb/<id>.jpg`），UI 优先读取 thumb
- 粘贴图片后，在方案A下会后台生成 thumb，并通过通知刷新 UI。

---

## 2. 实施：新增缩略图与附件服务（策略C→A）

新增文件：`Thread_Ver_0/Core/AttachmentThumbnails.swift`

### 2.1 路径约定（原图/缩略图）

```swift
// File: Thread_Ver_0/Core/AttachmentThumbnails.swift
// Func: ThumbnailStore.originalURL / ThumbnailStore.thumbURL
static func originalURL(folderURL: URL, imageId: String) -> URL {
    folderURL.appendingPathComponent("img/\(imageId).png")
}

static func thumbURL(folderURL: URL, imageId: String) -> URL {
    folderURL.appendingPathComponent("img/thumb/\(imageId).jpg")
}
```

### 2.2 策略开关（运行时）

```swift
// File: Thread_Ver_0/Core/AttachmentThumbnails.swift
// Type: ThumbnailPolicyMode
enum ThumbnailPolicyMode: String, CaseIterable {
    case onDemandC
    case precomputedA

    static let userDefaultsKey = "thumbnail_policy_mode"
}
```

### 2.3 downsample（ImageIO）与 thumb 落盘（JPEG）

```swift
// File: Thread_Ver_0/Core/AttachmentThumbnails.swift
// Func: ImageThumbnailer.downsampleCGImage / ImageThumbnailer.writeJPEG
static func downsampleCGImage(at url: URL, maxPixel: Int) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    let options: [CFString: Any] = [
        kCGImageSourceShouldCache: false,
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixel)
    ]
    return CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary)
}

static func writeJPEG(cgImage: CGImage, to url: URL, quality: CGFloat) -> Bool {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
        return false
    }
    CGImageDestinationAddImage(dest, cgImage, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    return CGImageDestinationFinalize(dest)
}
```

### 2.4 UI 刷新通知（thumb 生成/删除后）

```swift
// File: Thread_Ver_0/Core/AttachmentThumbnails.swift
// Type: Notification.Name.imageThumbnailDidUpdate
extension Notification.Name {
    /// userInfo["imageId"] = String
    static let imageThumbnailDidUpdate = Notification.Name("Thread_Ver_0.imageThumbnailDidUpdate")
}
```

---

## 3. 实施：RecordFormView 预览栏从占位图标 → 真实缩略图（保持比例）

文件：`Thread_Ver_0/RecordFormView.swift`

### 3.1 修改前：灰块 + photo 占位符

```swift
// File: Thread_Ver_0/RecordFormView.swift
// Scope: detailSection -> 图片附件预览栏（修改前示意）
RoundedRectangle(cornerRadius: 8)
    .fill(Color.gray.opacity(0.3))
    .frame(width: 60, height: 60)
    .overlay(
        Image(systemName: "photo")
            .foregroundColor(.gray)
    )
```

### 3.2 修改后：AttachmentThumbnailCell（异步读取缩略图 + aspect-fit）

```swift
// File: Thread_Ver_0/RecordFormView.swift
// Scope: detailSection -> 图片附件预览栏（修改后）
let mode = ThumbnailPolicyMode(rawValue: thumbnailModeRaw) ?? .onDemandC
AttachmentThumbnailCell(
    imageId: imageId,
    size: 60,
    mode: mode
) {
    // 点击预览逻辑保持不变（打开 ImagePreviewSheet）
    previewImageItem = ImagePreviewItem(id: imageId, imageIds: imageAttachments, index: index)
}
```

```swift
// File: Thread_Ver_0/RecordFormView.swift
// Type: AttachmentThumbnailCell（新增）
// 功能：使用 ImageThumbnailService 加载缩略图，并用 aspectRatio(.fit) 保持比例
if let img {
    Image(uiImage: img) // macOS 分支使用 Image(nsImage:)
        .resizable()
        .aspectRatio(contentMode: .fit)
        .padding(6)
} else {
    Image(systemName: "photo")
        .foregroundColor(.gray.opacity(0.8))
}
```

### 3.3 粘贴入口统一走服务（方案A自动后台生成 thumb）

```swift
// File: Thread_Ver_0/RecordFormView.swift
// Func: checkAndPasteImageFromClipboard / checkAndPasteImageFromClipboardMac / handleImagePaste
let mode = ThumbnailPolicyMode(rawValue: thumbnailModeRaw) ?? .onDemandC
let result = ImageAttachmentService.shared.savePastedImage(
    imageData: imageData,
    timestamp: pasteTimestamp,
    mode: mode
)
```

### 3.4 macOS NSItemProvider 粘贴：统一转 PNG 再落盘（避免后缀/内容不一致）

```swift
// File: Thread_Ver_0/RecordFormView.swift
// Func: handleImagePaste(_:)
// 说明：原始 data 可能是 jpeg/heic 等；工程约定落盘为 img/<id>.png，因此这里尽量转成 PNG。
let imageDataToSave: Data
if let nsImage = NSImage(data: imageData),
   let tiffData = nsImage.tiffRepresentation,
   let bitmapRep = NSBitmapImageRep(data: tiffData),
   let pngData = bitmapRep.representation(using: .png, properties: [:]) {
    imageDataToSave = pngData
} else {
    imageDataToSave = imageData
}
```

### 3.5 删除图片：同时删除原图 + thumb（若存在）

```swift
// File: Thread_Ver_0/RecordFormView.swift
// Func: deleteImage(at:)
switch ImageAttachmentService.shared.deleteImage(imageId: imageId) {
case .success:
    // 删除成功
case .failure(let error):
    // 打印错误
}
```

---

## 4. 实施：RecordEditSheet 粘贴入口也统一走服务

文件：`Thread_Ver_0/RecordEditSheet.swift`

```swift
// File: Thread_Ver_0/RecordEditSheet.swift
// Func: pasteImageFromClipboard()
let mode = ThumbnailPolicyMode(rawValue: thumbnailModeRaw) ?? .onDemandC
let saveResult = ImageAttachmentService.shared.savePastedImage(
    imageData: pngData,
    timestamp: timestamp,
    mode: mode
)
```

---

## 5. 编译错误修复：Cannot find type 'RecordError' in scope

### 5.1 现象

报错位置：`Thread_Ver_0/Core/AttachmentThumbnails.swift`  
错误：`Cannot find type 'RecordError' in scope`

### 5.2 根因

工程里 `RecordError` 是 **嵌套在 `RecordFileWriter` 内部** 的类型，而不是全局类型：

```swift
// File: Thread_Ver_0/Record.swift
// Type: RecordFileWriter.RecordError
class RecordFileWriter {
    enum RecordError: LocalizedError {
        case encodingFailed
        case writeFailed(Error)
        case readFailed(Error)
        case recordNotFound
    }
}
```

因此在 `AttachmentThumbnails.swift` 中直接写 `RecordError` 会找不到符号。

### 5.3 修复

把返回类型改为 `RecordFileWriter.RecordError`：

```swift
// File: Thread_Ver_0/Core/AttachmentThumbnails.swift
// Func: ImageAttachmentService.savePastedImage(...)
func savePastedImage(...) -> Result<String, RecordFileWriter.RecordError> {
    // ...
}
```

---

## 6. 验证要点（手动）

- 在“记录表单”页粘贴图片：
  - 预览栏应显示真实图片缩略图（等比），而非 `photo` 占位符。
  - 点击缩略图仍能进入预览 Sheet。
- 删除图片：
  - 原图 `img/<id>.png` 被删除；若存在 `img/thumb/<id>.jpg` 也应删除。
- 运行时切换：
  - `UserDefaults["thumbnail_policy_mode"] = "onDemandC"`：按需生成（不落盘）
  - `UserDefaults["thumbnail_policy_mode"] = "precomputedA"`：后台生成落盘 thumb，并通知刷新

