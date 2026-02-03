---
name: AttachmentThumbnail_Strategy_C_to_A
overview: 把“记录表单页粘贴图片后的占位图标”升级为等比缩略图显示，并做成可切换策略：早期默认方案C（按需从原图 downsample 显示），后期通过运行时开关切换到方案A（生成缩略图落盘缓存）。不改动 Record JSON 数据结构（attachments 仍为 [String] 图片ID）。
todos:
  - id: locate-paths
    content: 确认图片原图路径 img/<id>.png 与可访问目录获取方式，定义 thumb 存储约定 img/thumb/<id>.*
    status: pending
  - id: add-thumbnail-core
    content: 新增 ThumbnailStore/ImageThumbnailer，实现 downsample + 写入缩略图（ImageIO）
    status: pending
  - id: add-policy-runtime-flag
    content: 新增 ThumbnailPolicy（C/A 两实现）与 AppStorage 运行时开关
    status: pending
  - id: unify-paste-attach-service
    content: 新增 ImageAttachmentService，统一粘贴入口并在 A 模式后台生成 thumb + 通知刷新
    status: pending
  - id: update-form-ui
    content: RecordFormView 附件预览栏改为显示缩略图（scaledToFit），监听通知刷新
    status: pending
  - id: update-edit-sheet
    content: RecordEditSheet 粘贴入口改走统一服务
    status: pending
---

# 缩略图策略化落地（方案C→方案A）

## 现状定位（已确认）

- `Record.attachments` 是 `[String]?`，元素为图片ID（时间戳 `yyyyMMdd_HHmmss`）。
- 文件：[Thread_Ver_0/Record.swift](Thread_Ver_0/Record.swift)
- 图片保存位置：`RecordFileWriter.saveImage(..., timestamp:)` 写入到可访问目录下的 `img/<id>.png`。
- 文件：[Thread_Ver_0/Record.swift](Thread_Ver_0/Record.swift)
- 表单页缩略预览栏当前是“灰底方块 + `Image(systemName: "photo")` 占位”。
- 文件：[Thread_Ver_0/RecordFormView.swift](Thread_Ver_0/RecordFormView.swift)
- 粘贴图片入口：
- iOS：`RecordFormView.checkAndPasteImageFromClipboard()`（`UIPasteboard.general.image`）
- macOS：`RecordFormView.checkAndPasteImageFromClipboardMac()` / `handleImagePaste(...)`（`NSPasteboard` / `NSItemProvider`）
- 另有：`RecordEditSheet.pasteImageFromClipboard()`

## 目标

- **UI**：附件预览栏显示真实图片缩略图，**保持比例（Fit）**，未生成/不可读时退回占位。
- **策略**：运行时开关 `ThumbnailPolicyMode`：
- **方案C（早期默认）**：不预生成缩略图；UI 按需从原图 downsample 得到缩略图显示。
- **方案A（后期切换）**：生成缩略图并落盘（磁盘缓存），UI 优先读缩略图文件；缺失时后台补齐生成。
- **不改数据格式**：Record 仍只存 attachments id（`[String]`），缩略图路径按约定从 id 推导。

## 设计要点（避免后期切换带迁移成本）

- **缩略图命名约定**（默认）：`img/thumb/<id>.jpg`（或 `.png`），由 id 推导。
- **统一入口服务**：所有“粘贴图片→保存→追加附件→（可选）生成缩略图”走同一套 `ImageAttachmentService`，避免 `RecordFormView` 与 `RecordEditSheet` 分叉。
- **通知驱动刷新**：缩略图后台生成完成后发 `NotificationCenter` 通知，表单页用一个 `@State epoch` 触发重绘，从占位自动切到缩略图。

## 需要新增/修改的代码

### A) 新增：缩略图存储与生成工具

- 新增 `ThumbnailStore`：
- 获取 `originalURL(id)`（`img/<id>.png`）
- 获取 `thumbURL(id)`（`img/thumb/<id>.jpg`）
- `ensureThumbDir()`
- 新增 `Thumbnailer`：使用 `CGImageSourceCreateThumbnailAtIndex` downsample（保持比例），并写入 jpg/png。

建议新增文件：

- [Thread_Ver_0/Core/ThumbnailStore.swift](Thread_Ver_0/Core/ThumbnailStore.swift)
- [Thread_Ver_0/Core/ImageThumbnailer.swift](Thread_Ver_0/Core/ImageThumbnailer.swift)

### B) 新增：策略接口与运行时开关

- 新增 `ThumbnailPolicyMode`（`.onDemandC` / `.precomputedA`）
- 新增 `ThumbnailPolicy` 协议：
- `func bestThumbnailURL(id:maxPixel:) async -> URL?`（策略返回“最适合显示的 URL”，可能是 thumb，也可能是临时缓存）
- `func ensurePrecomputedThumbIfNeeded(id:)`（A 模式下触发生成）
- 开关存储：优先 `@AppStorage("thumbnail_policy_mode")`（后续可接远端配置）。

建议新增文件：

- [Thread_Ver_0/Core/ThumbnailPolicy.swift](Thread_Ver_0/Core/ThumbnailPolicy.swift)

### C) 新增：附件服务（统一粘贴逻辑）

- 新增 `ImageAttachmentService.addImageAttachment(imageData: Data) -> Result<String, RecordError>`
- 内部调用现有 `RecordFileWriter.saveImage(imageData, timestamp:)`
- 返回 imageId，并在 **A 模式**下异步生成 thumb（落盘）
- 生成完成后发通知：`Notification.Name.thumbnailReady(id)`

建议新增文件：

- [Thread_Ver_0/Core/ImageAttachmentService.swift](Thread_Ver_0/Core/ImageAttachmentService.swift)

### D) 修改：表单页缩略预览栏从“占位图标”改为“策略缩略图（等比 Fit）”

- 在 [Thread_Ver_0/RecordFormView.swift](Thread_Ver_0/RecordFormView.swift) 的附件预览栏：
- 每个 `imageId` 用 `ThumbnailPolicy` 获取 URL（优先 thumb；C 模式可直接 on-demand downsample 到临时缓存 URL 或直接加载 CGImage/PlatformImage）
- 显示：`scaledToFit()` + 固定 `frame(width: 60, height: 60)`
- 监听缩略图生成完成通知，更新 `@State thumbEpoch += 1` 触发重绘

### E) 修改：粘贴入口统一使用服务

- `RecordFormView.checkAndPasteImageFromClipboard()` / `checkAndPasteImageFromClipboardMac()` / `handleImagePaste(...)`
- `RecordEditSheet.pasteImageFromClipboard()`

全部改为：

- 提取 imageData 后调用 `ImageAttachmentService.addImageAttachment(imageData:)`
- 成功则 `imageAttachments.append(id)`

## 验收点

- iOS/macOS：粘贴图片后，附件栏从占位变为**保持比例**的缩略图；点按仍能进入预览（沿用现有 `previewImageItem` 逻辑）。
- 策略开关：
- C：不生成 thumb 文件，依然能显示缩略图（按需 downsample）。
- A：生成 `img/thumb/<id>.*`，生成完成后 UI 自动刷新为 thumb（磁盘缓存）。

## 风险与控制

- 大图解码卡顿：C 模式必须使用 ImageIO downsample（不要直接 `UIImage(contentsOfFile:)` 读原图做缩小）。
- 目录权限：沿用 `Config.shared.getAccessibleFolderURL()` 的 security-scoped 访问模式；thumb 也写在同一可访问目录下。