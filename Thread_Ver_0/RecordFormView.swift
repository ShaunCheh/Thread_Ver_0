//
//  RecordFormView.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/10/6.
//

import SwiftUI
#if os(iOS)
import UIKit
import AVKit
import PhotosUI
import UniformTypeIdentifiers
#elseif os(macOS)
import AppKit
#endif

#if os(iOS)
/// iOS15+：从系统相册选择照片/视频（PHPicker）
/// - Purpose: SwiftUI sheet 入口；返回原始 PHPickerResult 给上层处理（落盘/建模由调用方决定）
struct PhotoVideoPicker: UIViewControllerRepresentable {
    var selectionLimit: Int = 0
    var onPicked: ([PHPickerResult]) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.selectionLimit = selectionLimit
        config.filter = .any(of: [.images, .videos])

        let vc = PHPickerViewController(configuration: config)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPicked: onPicked)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let onPicked: ([PHPickerResult]) -> Void
        init(onPicked: @escaping ([PHPickerResult]) -> Void) {
            self.onPicked = onPicked
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            onPicked(results)
        }
    }
}
#endif

// MARK: - Attachment Preview Item
struct AttachmentPreviewItem: Identifiable {
    let id: String               // 用于 Identifiable（稳定即可）
    let attachments: [AttachmentRef]
    let index: Int
}

struct RecordFormView: View {
    // 移除 @ObservedObject 以避免不必要的视图重绘
    // 直接在需要时读取 Config.shared
    
    /// nil 表示“未选择类型”，未选择时不允许提交
    @State private var selectedType: Record.RecordType? = nil
    @State private var detailText: String = ""
    @State private var selectedDate: Date = Date()  // 选中的日期时间
    @State private var showingAlert = false
    @State private var alertMessage = ""
    @State private var alertTitle = ""
    @FocusState private var isDetailFocused: Bool
    @State private var attachments: [AttachmentRef] = []  // 附件（图片/视频）
    @State private var previewAttachmentItem: AttachmentPreviewItem? = nil  // 当前预览的附件
    #if os(iOS)
    @State private var isPhotoPickerPresented: Bool = false
    #endif
    @State private var availableThreads: [Thread] = []
    @State private var selectedThreadUUID: String? = nil
    let refreshTrigger: Int
    // 是否被用户手动调整过时间（包括调整DatePicker或点击“当前”按钮）
    @State private var userAdjustedTime: Bool = false
    // 内部标记：避免程序性修改selectedDate时被判定为用户修改
    @State private var isProgrammaticDateChange: Bool = false

    // 缩略图策略（运行时可切换；默认 onDemandC）
    @AppStorage(ThumbnailPolicyMode.userDefaultsKey) private var thumbnailModeRaw: String = ThumbnailPolicyMode.onDemandC.rawValue
    
    var body: some View {
        VStack(spacing: 20) {
            // 标题和类型选择器
            headerSection
            
            // 日期时间选择器
            dateTimeSection
            
            // Thread 选择器
            threadPickerSection
            
            // Detail输入框和图片预览
            detailSection
            
            // Confirm按钮
            confirmButton
            
            Spacer()
        }
        .onAppear {
            loadThreads()
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 400)
        #endif
        .sheet(item: $previewAttachmentItem) { item in
            AttachmentPreviewSheet(
                attachments: item.attachments,
                initialIndex: item.index,
                onDeleteCurrent: {
                    deleteAttachment(at: item.index)
                }
            )
        }
        .alert(alertTitle, isPresented: $showingAlert) {
            Button("确定", role: .cancel) { }
        } message: {
            Text(alertMessage)
        }
        #if os(iOS)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    isDetailFocused = false
                }
            }
        }
        #endif
        .onAppear {
            // 当视图出现时，若尚未手动调整时间，则更新为当前时间
            if !userAdjustedTime {
                isProgrammaticDateChange = true
                selectedDate = Date()
                DispatchQueue.main.async {
                    isProgrammaticDateChange = false
                }
                Debugger.log("⏰ RecordFormView onAppear: 自动更新时间为当前")
            }
            Debugger.log("🔄 RecordFormView出现，refreshTrigger = \(refreshTrigger)")
        }
        .onChange(of: refreshTrigger) { newValue in
            // 仅当用户未手动调整时间时，才响应外部触发的时间更新
            if !userAdjustedTime {
                isProgrammaticDateChange = true
                selectedDate = Date()
                DispatchQueue.main.async {
                    isProgrammaticDateChange = false
                }
                Debugger.log("⏰ RecordFormView onChange: refreshTrigger变化，自动更新时间为当前")
            }
            Debugger.log("🔄 RecordFormView检测到refreshTrigger变化: \(newValue)")
        }
        .onChange(of: Config.shared.selectedFolderPath) { _ in
            loadThreads()
        }
    }
    
    // MARK: - View Components
    
    private var headerSection: some View {
        Group {
            // 标题
            Text("记录表单")
                .font(.title)
                .fontWeight(.bold)
        }
    }
    
    private var dateTimeSection: some View {
        // 日期时间选择器
        VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("时间:")
                        .font(.headline)
                    
                    Spacer()
                    
                    // 获取当前时间按钮
                    Button(action: {
                        // 复位：设置为当前时间，并清除“手动调整”状态，使后续切换Tab时可再次自动刷新
                        isProgrammaticDateChange = true
                        selectedDate = Date()
                        DispatchQueue.main.async { isProgrammaticDateChange = false }
                        userAdjustedTime = false
                        Debugger.log("⏰ 复位时间为当前，并清除手动调整标记")
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "clock.arrow.circlepath")
                            Text("复位")
                        }
                        .font(.subheadline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.1))
                        .foregroundColor(.accentColor)
                        .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                }
                
                // DatePicker（年月日时分秒）
                DatePicker(
                    "",
                    selection: $selectedDate,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .datePickerStyle(.compact)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                // 监听日期变更：非程序性变更时，标记为用户手动调整
                .onChange(of: selectedDate) { _ in
                    if !isProgrammaticDateChange {
                        userAdjustedTime = true
                        Debugger.log("🖐️ 用户通过DatePicker调整了时间")
                    }
                }
                
                // 显示格式化后的时间字符串
                HStack {
                    Text("格式化: ")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(formatDateToRecordTime(selectedDate))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(4)
                }
            }
            .padding()
            .background(Color.gray.opacity(0.05))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
            )
    }
    
    private var threadPickerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Thread")
                .font(.headline)
            Menu {
                Button("未选择任何 Thread") {
                    selectedThreadUUID = nil
                    Debugger.log("🧵 ThreadPicker: 清除选择")
                }
                if availableThreads.isEmpty {
                    Text("暂无 Thread")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(availableThreads) { thread in
                        Button(action: {
                            selectedThreadUUID = thread.uuid
                            Debugger.log("🧵 ThreadPicker: 选中 \(thread.uuid)")
                        }) {
                            HStack {
                                Text(thread.title)
                                if selectedThreadUUID == thread.uuid {
                                    Spacer()
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            } label: { threadPickerLabel }
            
            Text("类型")
                .font(.headline)
            Menu {
                Button("未选择类型") {
                    selectedType = nil
                    Debugger.log("🏷️ TypePicker: 清除选择")
                }
                Button {
                    selectedType = .cue
                    Debugger.log("🏷️ TypePicker: 选中 cue")
                } label: {
                    HStack {
                        Text("cue")
                        if selectedType == .cue {
                            Spacer()
                            Image(systemName: "checkmark")
                        }
                    }
                }
                Button {
                    selectedType = .move
                    Debugger.log("🏷️ TypePicker: 选中 move")
                } label: {
                    HStack {
                        Text("move")
                        if selectedType == .move {
                            Spacer()
                            Image(systemName: "checkmark")
                        }
                    }
                }
            } label: { typePickerLabel }
        }
        .padding()
        .background(Color.gray.opacity(0.05))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.gray.opacity(0.3), lineWidth: 1)
        )
    }
    
    private var detailSection: some View {
        // Detail输入框
        VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Detail:")
                        .font(.headline)
                    
                    #if os(iOS)
                    Spacer()
                    
                    // iOS专用：粘贴图片按钮
                    Button(action: {
                        checkAndPasteImageFromClipboard()
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "photo.on.rectangle.angled")
                            Text("粘贴图片")
                        }
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.blue.opacity(0.1))
                        .foregroundColor(.blue)
                        .cornerRadius(4)
                    }
                    .buttonStyle(.plain)

                    // iOS专用：从相册选择（照片/视频）
                    Button(action: {
                        isPhotoPickerPresented = true
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "photo.on.rectangle")
                            Text("从相册选择")
                        }
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.12))
                        .foregroundColor(.green)
                        .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                    .sheet(isPresented: $isPhotoPickerPresented) {
                        PhotoVideoPicker(selectionLimit: 0) { results in
                            handlePickedFromPhotoLibrary(results: results)
                        }
                    }
                    #elseif os(macOS)
                    Spacer()
                    
                    // macOS专用：粘贴图片按钮
                    Button(action: {
                        checkAndPasteImageFromClipboardMac()
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "photo.on.rectangle.angled")
                            Text("粘贴图片")
                        }
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.blue.opacity(0.1))
                        .foregroundColor(.blue)
                        .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                    #endif
                }
                
                // 图片附件预览栏
                if !attachments.isEmpty {
                    let mode = ThumbnailPolicyMode(rawValue: thumbnailModeRaw) ?? .onDemandC
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(attachments.enumerated()), id: \.offset) { index, att in
                                switch att.kind {
                                case .image:
                                    AttachmentThumbnailCell(
                                        imageId: att.id,
                                        size: 60,
                                        mode: mode
                                    ) {
                                        previewAttachmentItem = AttachmentPreviewItem(
                                            id: att.debugKey,
                                            attachments: attachments,
                                            index: index
                                        )
                                    }
                                case .video:
                                    VideoAttachmentPlaceholderCell(size: 60) {
                                        previewAttachmentItem = AttachmentPreviewItem(
                                            id: att.debugKey,
                                            attachments: attachments,
                                            index: index
                                        )
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .frame(height: 70)
                }
                
                #if os(macOS)
                TextEditor(text: $detailText)
                    .font(.body)
                    .frame(minHeight: 150)
                    .padding(8)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    )
                #elseif os(iOS)
                TextEditor(text: $detailText)
                    .font(.body)
                    .frame(minHeight: 150)
                    .padding(8)
                    .background(Color(.systemGray6))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                    )
                    .focused($isDetailFocused)
                #endif
        }
    }
    
    private var confirmButton: some View {
        // Confirm按钮
        Button(action: {
                #if os(iOS)
                isDetailFocused = false // 收起键盘
                #endif
                handleConfirm()
            }) {
                Label("Confirm", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(selectedType == nil ? Color.gray.opacity(0.5) : Color.accentColor)
                    .foregroundColor(.white)
                    .cornerRadius(10)
        }
        .buttonStyle(.plain)
        .disabled(selectedType == nil)
    }
    
    // MARK: - Helper Functions
    
    #if os(iOS)
    /// iOS15+：从系统相册选择（照片/视频）
    private func handlePickedFromPhotoLibrary(results: [PHPickerResult]) {
        guard !results.isEmpty else { return }

        let mode = ThumbnailPolicyMode(rawValue: thumbnailModeRaw) ?? .onDemandC
        let group = DispatchGroup()

        for r in results {
            let p = r.itemProvider

            if p.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                group.enter()
                p.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                    defer { group.leave() }
                    guard let data else {
                        Debugger.error("🖼️ 相册选择：读取图片数据失败: \(error?.localizedDescription ?? "unknown")")
                        return
                    }
                    guard let uiImage = UIImage(data: data),
                          let png = uiImage.pngData() else {
                        Debugger.error("🖼️ 相册选择：无法转换为 PNG")
                        return
                    }

                    let id = newAttachmentID()
                    let save = ImageAttachmentService.shared.savePastedImage(imageData: png, timestamp: id, mode: mode)
                    switch save {
                    case .success(let imageId):
                        DispatchQueue.main.async {
                            attachments.append(.image(id: imageId, ext: "png"))
                        }
                    case .failure(let e):
                        Debugger.error("🖼️ 相册选择：保存图片失败: \(e.localizedDescription)")
                    }
                }
                continue
            }

            if p.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
                group.enter()
                p.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { url, error in
                    defer { group.leave() }
                    guard let url else {
                        Debugger.error("🎞️ 相册选择：读取视频文件失败: \(error?.localizedDescription ?? "unknown")")
                        return
                    }
                    let id = newAttachmentID()
                    let save = RecordFileWriter.saveVideo(from: url, timestamp: id)
                    switch save {
                    case .success(let ref):
                        DispatchQueue.main.async {
                            attachments.append(ref)
                        }
                    case .failure(let e):
                        Debugger.error("🎞️ 相册选择：保存视频失败: \(e.localizedDescription)")
                    }
                }
                continue
            }
        }

        group.notify(queue: .main) {
            alertTitle = "已添加 ✅"
            alertMessage = "已从相册添加 \(results.count) 个项目\n当前附件数: \(attachments.count)"
            showingAlert = true
        }
    }

    /// 生成附件ID（避免多选时同秒冲突）
    private func newAttachmentID() -> String {
        let base = formatDateToRecordTime(Date())
        let suffix = String(format: "%04d", Int.random(in: 0...9999))
        return "\(base)_\(suffix)"
    }

    /// iOS专用：检查剪贴板并粘贴图片
    private func checkAndPasteImageFromClipboard() {
        let pasteboard = UIPasteboard.general
        
        // 检查剪贴板是否有图片
        guard pasteboard.hasImages, let image = pasteboard.image else {
            Debugger.log("🖼️ 剪贴板中没有图片")
            alertTitle = "无图片"
            alertMessage = "剪贴板中没有图片，请先复制一张图片"
            showingAlert = true
            return
        }
        
        Debugger.log("🖼️ 检测到剪贴板中有图片")
        
        // 将 UIImage 转换为 PNG 数据
        guard let imageData = image.pngData() else {
            Debugger.error("🖼️ 无法将图片转换为PNG数据")
            alertTitle = "转换失败"
            alertMessage = "无法处理该图片"
            showingAlert = true
            return
        }
        
        Debugger.log("🖼️ 图片数据大小: \(imageData.count) 字节")
        
        // 生成时间戳（粘贴时的时间）
        let pasteTimestamp = formatDateToRecordTime(Date())
        Debugger.log("🖼️ 粘贴时间戳: \(pasteTimestamp)")

        // 保存图片（并按策略生成/读取缩略图）
        let mode = ThumbnailPolicyMode(rawValue: thumbnailModeRaw) ?? .onDemandC
        let result = ImageAttachmentService.shared.savePastedImage(imageData: imageData, timestamp: pasteTimestamp, mode: mode)
        
        switch result {
        case .success(let imageId):
            attachments.append(.image(id: imageId, ext: "png"))
            Debugger.success("🖼️ 图片保存成功，ID: \(imageId)")
            Debugger.log("🖼️ 当前附件数量: \(attachments.count)")
            
            alertTitle = "图片已添加 ✅"
            alertMessage = "图片已成功添加到附件列表\n当前附件数: \(attachments.count)"
            showingAlert = true
        case .failure(let error):
            Debugger.error("🖼️ 图片保存失败: \(error.localizedDescription)")
            alertTitle = "保存失败"
            alertMessage = error.localizedDescription
            showingAlert = true
        }
    }
    #endif
    
    #if os(macOS)
    /// macOS专用：检查剪贴板并粘贴图片
    private func checkAndPasteImageFromClipboardMac() {
        let pasteboard = NSPasteboard.general
        
        Debugger.log("🖼️ macOS: 检查剪贴板内容")
        
        // 打印剪贴板中的所有类型
        if let types = pasteboard.types {
            Debugger.log("🖼️ 剪贴板类型数量: \(types.count)")
            for type in types {
                Debugger.log("🖼️ 类型: \(type.rawValue)")
            }
        }
        
        // 检查剪贴板是否有图片
        guard let image = NSImage(pasteboard: pasteboard) else {
            Debugger.log("🖼️ 剪贴板中没有图片")
            alertTitle = "无图片"
            alertMessage = "剪贴板中没有图片，请先复制一张图片"
            showingAlert = true
            return
        }
        
        Debugger.log("🖼️ 检测到剪贴板中有图片")
        
        // 将 NSImage 转换为 PNG 数据
        guard let tiffData = image.tiffRepresentation,
              let bitmapRep = NSBitmapImageRep(data: tiffData),
              let imageData = bitmapRep.representation(using: .png, properties: [:]) else {
            Debugger.error("🖼️ 无法将图片转换为PNG数据")
            alertTitle = "转换失败"
            alertMessage = "无法处理该图片"
            showingAlert = true
            return
        }
        
        Debugger.log("🖼️ 图片数据大小: \(imageData.count) 字节")
        
        // 生成时间戳（粘贴时的时间）
        let pasteTimestamp = formatDateToRecordTime(Date())
        Debugger.log("🖼️ 粘贴时间戳: \(pasteTimestamp)")

        // 保存图片（并按策略生成/读取缩略图）
        let mode = ThumbnailPolicyMode(rawValue: thumbnailModeRaw) ?? .onDemandC
        let result = ImageAttachmentService.shared.savePastedImage(imageData: imageData, timestamp: pasteTimestamp, mode: mode)
        
        switch result {
        case .success(let imageId):
            attachments.append(.image(id: imageId, ext: "png"))
            Debugger.success("🖼️ 图片保存成功，ID: \(imageId)")
            Debugger.log("🖼️ 当前附件数量: \(attachments.count)")
            
            alertTitle = "图片已添加 ✅"
            alertMessage = "图片已成功添加到附件列表\n当前附件数: \(attachments.count)"
            showingAlert = true
        case .failure(let error):
            Debugger.error("🖼️ 图片保存失败: \(error.localizedDescription)")
            alertTitle = "保存失败"
            alertMessage = error.localizedDescription
            showingAlert = true
        }
    }
    #endif
    
    /// 处理粘贴事件
    private func handlePaste(providers: [NSItemProvider]) {
        Debugger.log("🖼️ macOS: 粘贴事件触发，providers 数量: \(providers.count)")
        
        // 打印所有 provider 的类型标识符
        for (index, provider) in providers.enumerated() {
            Debugger.log("🖼️ Provider[\(index)] 注册的类型:")
            if let identifiers = provider.registeredTypeIdentifiers as? [String] {
                for identifier in identifiers {
                    Debugger.log("  - \(identifier)")
                }
            }
        }
        
        // 优先检查图片
        if let imageProvider = providers.first(where: { $0.hasItemConformingToTypeIdentifier("public.image") }) {
            Debugger.log("🖼️ 找到图片类型的 provider，开始处理")
            handleImagePaste(imageProvider)
        } else {
            Debugger.log("🖼️ 未找到图片类型的 provider")
        }
    }
    
    /// 处理图片粘贴
    private func handleImagePaste(_ provider: NSItemProvider) {
        Debugger.log("🖼️ 检测到图片粘贴")
        
        provider.loadDataRepresentation(forTypeIdentifier: "public.image") { data, error in
            guard let imageData = data, error == nil else {
                Debugger.error("🖼️ 加载图片数据失败: \(error?.localizedDescription ?? "未知错误")")
                return
            }
            
            #if os(macOS)
            // 统一落盘为 PNG：避免“内容是jpeg但文件名后缀是png”导致后续处理不一致
            let imageDataToSave: Data
            if let nsImage = NSImage(data: imageData),
               let tiffData = nsImage.tiffRepresentation,
               let bitmapRep = NSBitmapImageRep(data: tiffData),
               let pngData = bitmapRep.representation(using: .png, properties: [:]) {
                imageDataToSave = pngData
            } else {
                imageDataToSave = imageData
            }
            #else
            let imageDataToSave = imageData
            #endif

            Debugger.log("🖼️ 图片数据大小: \(imageDataToSave.count) 字节")
            
            // 生成时间戳（粘贴时的时间）
            let pasteTimestamp = formatDateToRecordTime(Date())
            Debugger.log("🖼️ 粘贴时间戳: \(pasteTimestamp)")

            // 保存图片（并按策略生成/读取缩略图）
            let mode = ThumbnailPolicyMode(rawValue: self.thumbnailModeRaw) ?? .onDemandC
            let result = ImageAttachmentService.shared.savePastedImage(imageData: imageDataToSave, timestamp: pasteTimestamp, mode: mode)
            
            DispatchQueue.main.async {
                switch result {
                case .success(let imageId):
                    self.attachments.append(.image(id: imageId, ext: "png"))
                    Debugger.success("🖼️ 图片保存成功，ID: \(imageId)")
                    Debugger.log("🖼️ 当前附件数量: \(self.attachments.count)")
                case .failure(let error):
                    Debugger.error("🖼️ 图片保存失败: \(error.localizedDescription)")
                }
            }
        }
    }
    
    /// 格式化日期为 Record 的 time 格式（yyyyMMdd_HHmmss）
    private func formatDateToRecordTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter.string(from: date)
    }
    
    private func displayedThreadTitle() -> String {
        guard let selectedUUID = selectedThreadUUID else {
            return "未选择任何 Thread"
        }
        if let thread = availableThreads.first(where: { $0.uuid == selectedUUID }) {
            return thread.title
        } else {
            // 若原选择已不存在，清除选择
            selectedThreadUUID = nil
            return "未选择任何 Thread"
        }
    }
    
    private var threadPickerLabel: some View {
        HStack {
            Text(displayedThreadTitle())
                .foregroundColor(selectedThreadUUID == nil ? .secondary : .primary)
            Spacer()
            Image(systemName: "chevron.down")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.05))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.gray.opacity(0.3), lineWidth: 1)
        )
    }
    
    private func displayedTypeTitle() -> String {
        guard let selected = selectedType else {
            return "未选择类型"
        }
        return selected.rawValue
    }
    
    private var typePickerLabel: some View {
        HStack {
            Text(displayedTypeTitle())
                .foregroundColor(selectedType == nil ? .secondary : .primary)
            Spacer()
            Image(systemName: "chevron.down")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.05))
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.gray.opacity(0.3), lineWidth: 1)
        )
    }
    
    private func loadThreads() {
        guard Config.shared.selectedFolderPath != nil else {
            availableThreads = []
            selectedThreadUUID = nil
            Debugger.log("🧵 ThreadPicker: 未选择文件夹，线程列表置空")
            return
        }
        
        switch ThreadStore.loadThreads() {
        case .success(let threads):
            availableThreads = threads
            if let selectedUUID = selectedThreadUUID,
               !threads.contains(where: { $0.uuid == selectedUUID }) {
                Debugger.log("🧵 ThreadPicker: 原选择的 Thread 已不存在，自动清除")
                selectedThreadUUID = nil
            }
            Debugger.log("🧵 ThreadPicker: 加载线程数量 \(threads.count)")
        case .failure(let error):
            availableThreads = []
            selectedThreadUUID = nil
            Debugger.error("🧵 ThreadPicker: 加载线程失败 - \(error.localizedDescription)")
        }
    }
    
    private func handleConfirm() {
        Debugger.log("=== 开始处理Confirm按钮点击 ===")
        
        // 检查是否选择了文件夹（改为基于文件夹下的默认文件保存）
        Debugger.log("检查是否选择了文件夹...")
        guard let folderPath = Config.shared.selectedFolderPath else {
            Debugger.error("未选择文件夹")
            alertTitle = "未选择文件夹"
            alertMessage = "请先选择一个文件夹用于保存记录（将在该文件夹下的 defaultStore1.txt 中保存）"
            showingAlert = true
            return
        }
        Debugger.success("文件夹已选择: \(folderPath)")
        
        // 检查detail是否为空
        Debugger.log("检查detail内容...")
        Debugger.log("原始detail长度: \(detailText.count)")
        let trimmedDetail = detailText.trimmingCharacters(in: .whitespacesAndNewlines)
        Debugger.log("去除空白后的detail长度: \(trimmedDetail.count)")
        
        if trimmedDetail.isEmpty {
            Debugger.error("detail为空")
            alertTitle = "输入错误"
            alertMessage = "请输入详细信息"
            showingAlert = true
            return
        }
        Debugger.success("detail验证通过")
        
        // 检查是否选择了记录类型
        // 注意：这里不要用同名变量遮蔽 @State selectedType，否则后续清空表单时会出现 “selectedType is a 'let' constant”
        guard let selectedTypeValue = selectedType else {
            Debugger.error("未选择记录类型")
            alertTitle = "输入错误"
            alertMessage = "请选择记录类型（cue / move）"
            showingAlert = true
            return
        }
        
        // 创建记录（使用自定义时间）
        Debugger.log("创建记录...")
        Debugger.log("记录类型: \(selectedTypeValue.rawValue)")
        Debugger.log("记录时间: \(formatDateToRecordTime(selectedDate))")
        Debugger.log("附件数量: \(attachments.count)")
        let selectedThreadRefs: [String]? = {
            guard let selectedUUID = selectedThreadUUID,
                  availableThreads.contains(where: { $0.uuid == selectedUUID }) else {
                return nil
            }
            return [selectedUUID]
        }()
        if let threadRefs = selectedThreadRefs {
            Debugger.log("关联 Thread UUID: \(threadRefs.joined(separator: ", "))")
        }
        let record = Record(
            type: selectedTypeValue,
            detail: trimmedDetail, 
            customDate: selectedDate,
            attachments: attachments.isEmpty ? nil : attachments,
            threadRefs: selectedThreadRefs
        )
        Debugger.success("记录创建成功，UUID: \(record.uuid)")
        Debugger.success("记录时间: \(record.time)")
        if let attachments = record.attachments {
            Debugger.success("记录附件: \(attachments.map { $0.debugKey }.joined(separator: ", "))")
        }
        
        // 写入文件（仅写入：所选文件夹下的 defaultStore1.txt，使用 JSON 数组格式）
        Debugger.log("调用 RecordFileWriter.appendRecordToFolderStore...")
        let result = RecordFileWriter.appendRecordToFolderStore(record)
        
        switch result {
        case .success:
            Debugger.success("=== 记录保存成功！===")
            
            // 验证文件内容（读取文件夹下的 defaultStore1.txt 并展示记录总数）
            do {
                guard let folderURL = Config.shared.getAccessibleFolderURL() else {
                    Debugger.error("验证时无法获取文件夹URL")
                    alertTitle = "保存成功"
                    alertMessage = "记录已成功追加到文件夹\n路径: \(folderPath)\n文件: defaultStore1.txt"
                    showingAlert = true
                    detailText = ""
                    selectedType = nil
                    return
                }

                // 开始访问安全作用域资源（文件夹）
                let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
                defer {
                    if didStartAccessing {
                        folderURL.stopAccessingSecurityScopedResource()
                    }
                }

                let fileURL = folderURL.appendingPathComponent("defaultStore1.txt")
                let content = try String(contentsOf: fileURL, encoding: .utf8)
                let data = content.data(using: .utf8) ?? Data()
                let records = try JSONDecoder().decode([Record].self, from: data)
                Debugger.log("📄 文件验证 - 记录数: \(records.count)")
                Debugger.log("📄 文件验证 - 总字节数: \(content.count)")

                alertTitle = "保存成功 ✅"
                alertMessage = """
                记录已成功追加到文件夹
                路径: \(folderPath) 
                文件: defaultStore1.txt
                当前共有 \(records.count) 条记录
                文件大小: \(content.count) 字节
                """
            } catch {
                Debugger.error("验证文件时出错: \(error)")
                alertTitle = "保存成功"
                alertMessage = "记录已成功追加到文件夹\n路径: \(folderPath)\n文件: defaultStore1.txt"
            }
            
            showingAlert = true
            
            // 清空表单
            Debugger.log("清空表单")
            detailText = ""
            selectedType = nil
            attachments = []  // 清空附件列表
            // 重置为当前时间（程序性变更），并重置手动标记，便于下次切换可自动刷新
            isProgrammaticDateChange = true
            selectedDate = Date()
            DispatchQueue.main.async { isProgrammaticDateChange = false }
            userAdjustedTime = false
            
        case .failure(let error):
            Debugger.error("=== 记录保存失败！===")
            Debugger.error("错误: \(error.localizedDescription)")
            alertTitle = "保存失败"
            alertMessage = error.localizedDescription
            showingAlert = true
        }
    }
    
    /// 删除指定索引的附件（图片/视频）
    private func deleteAttachment(at index: Int) {
        guard index >= 0, index < attachments.count else { return }
        let att = attachments[index]
        switch att.kind {
        case .image:
            let imageId = att.id
            Debugger.log("🗑️ 开始删除图片: \(imageId)")
            switch ImageAttachmentService.shared.deleteImage(imageId: imageId) {
            case .success:
                Debugger.success("🗑️ 图片（含缩略图）删除成功: \(imageId)")
            case .failure(let error):
                Debugger.error("🗑️ 删除图片（含缩略图）失败: \(error.localizedDescription)")
            }
        case .video:
            Debugger.log("🗑️ 开始删除视频: \(att.id).\(att.ext)")
            switch RecordFileWriter.deleteVideo(id: att.id, ext: att.ext) {
            case .success:
                Debugger.success("🗑️ 视频删除成功: \(att.id).\(att.ext)")
            case .failure(let error):
                Debugger.error("🗑️ 删除视频失败: \(error.localizedDescription)")
            }
        }

        attachments.remove(at: index)
        Debugger.log("🗑️ 从附件列表移除，剩余: \(attachments.count)")
        previewAttachmentItem = nil
    }
}

// MARK: - Attachment Thumbnail Cell (shows aspect-fit thumb)

/// 视频附件占位缩略图（方案C：先不生成视频缩略图）
private struct VideoAttachmentPlaceholderCell: View {
    let size: CGFloat
    let onTap: () -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.gray.opacity(0.15))

            VStack(spacing: 6) {
                Image(systemName: "video.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.secondary)
                Text("视频")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

private struct AttachmentThumbnailCell: View {
    let imageId: String
    let size: CGFloat
    let mode: ThumbnailPolicyMode
    let onTap: () -> Void

    @State private var img: PlatformImage? = nil
    @State private var epoch: Int = 0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.gray.opacity(0.15))

            if let img {
                #if os(iOS)
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(6)
                #elseif os(macOS)
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(6)
                #endif
            } else {
                Image(systemName: "photo")
                    .foregroundColor(.gray.opacity(0.8))
            }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .onReceive(NotificationCenter.default.publisher(for: .imageThumbnailDidUpdate)) { n in
            guard let id = n.userInfo?["imageId"] as? String, id == imageId else { return }
            epoch += 1
        }
        .task(id: "\(mode.rawValue)|\(imageId)|\(epoch)") {
            let maxPixel = Self.maxPixel(for: size)
            img = await Task.detached(priority: .utility) {
                ImageThumbnailService.shared.loadThumbnail(imageId: imageId, maxPixel: maxPixel, mode: mode)
            }.value
        }
    }

    private static func maxPixel(for size: CGFloat) -> Int {
        #if os(iOS)
        let s = UIScreen.main.scale
        #elseif os(macOS)
        let s = NSScreen.main?.backingScaleFactor ?? 2.0
        #endif
        // 预览 cell 60x60：给一点冗余，避免细节糊
        return Int((size * s) * 2.0)
    }
}

// MARK: - Attachment Preview Sheet (image + video)
/// 方案C：附件预览（图片可浏览；视频可播放；视频缩略图暂用占位符）
private struct AttachmentPreviewSheet: View {
    let attachments: [AttachmentRef]
    let initialIndex: Int
    let onDeleteCurrent: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var currentIndex: Int

    // 在预览期间保持 folderURL 可访问（视频播放会延迟读取文件）
    @State private var folderURL: URL? = nil
    @State private var didStartAccessingFolder: Bool = false

    init(attachments: [AttachmentRef], initialIndex: Int, onDeleteCurrent: @escaping () -> Void) {
        self.attachments = attachments
        self.initialIndex = initialIndex
        self.onDeleteCurrent = onDeleteCurrent
        self._currentIndex = State(initialValue: initialIndex)
    }

    var body: some View {
        #if os(iOS)
        NavigationView {
            VStack(spacing: 0) {
                TabView(selection: $currentIndex) {
                    ForEach(Array(attachments.enumerated()), id: \.offset) { index, att in
                        Group {
                            switch att.kind {
                            case .image:
                                if let data = loadImage(att.id),
                                   let uiImage = UIImage(data: data) {
                                    Image(uiImage: uiImage)
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                } else {
                                    Text("无法加载图片").foregroundColor(.secondary)
                                }
                            case .video:
                                if let url = videoURL(att) {
                                    VideoPlayer(player: AVPlayer(url: url))
                                } else {
                                    Text("无法加载视频").foregroundColor(.secondary)
                                }
                            }
                        }
                        .tag(index)
                        .padding()
                    }
                }
                .tabViewStyle(.page)
                .indexViewStyle(.page(backgroundDisplayMode: .always))

                if attachments.count > 1 {
                    Text("\(currentIndex + 1) / \(attachments.count)")
                        .font(.headline)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(Color(UIColor.systemBackground).opacity(0.9))
                }
            }
            .navigationTitle("附件预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) {
                        onDeleteCurrent()
                        dismiss()
                    } label: {
                        Label("删除当前", systemImage: "trash")
                    }
                }
            }
        }
        .onAppear {
            guard folderURL == nil else { return }
            guard let u = Config.shared.getAccessibleFolderURL() else { return }
            folderURL = u
            didStartAccessingFolder = u.startAccessingSecurityScopedResource()
        }
        .onDisappear {
            if didStartAccessingFolder, let u = folderURL {
                u.stopAccessingSecurityScopedResource()
            }
            didStartAccessingFolder = false
        }
        #else
        Text("附件预览仅在 iOS 实现")
        #endif
    }

    private func loadImage(_ imageId: String) -> Data? {
        guard let folderURL else { return nil }
        let url = folderURL.appendingPathComponent("img/\(imageId).png")
        return try? Data(contentsOf: url)
    }

    private func videoURL(_ att: AttachmentRef) -> URL? {
        guard att.kind == .video else { return nil }
        guard let folderURL else { return nil }
        return folderURL.appendingPathComponent("vid/\(att.id).\(att.ext)")
    }
}

// MARK: - Image Preview Sheet
struct ImagePreviewSheet: View {
    let imageIds: [String]  // 所有图片ID
    let initialIndex: Int   // 初始显示的索引
    let onDelete: () -> Void
    @Environment(\.dismiss) var dismiss
    @State private var currentIndex: Int
    
    init(imageIds: [String], initialIndex: Int, onDelete: @escaping () -> Void) {
        self.imageIds = imageIds
        self.initialIndex = initialIndex
        self.onDelete = onDelete
        self._currentIndex = State(initialValue: initialIndex)
        Debugger.log("🖼️ ImagePreviewSheet: 初始化，图片数量 = \(imageIds.count)，初始索引 = \(initialIndex)")
    }
    
    // 兼容旧的单图片API
    init(imageId: String, onDelete: @escaping () -> Void) {
        self.imageIds = [imageId]
        self.initialIndex = 0
        self.onDelete = onDelete
        self._currentIndex = State(initialValue: 0)
        Debugger.log("🖼️ ImagePreviewSheet: 初始化（单图模式），imageId = \(imageId)")
    }
    
    var body: some View {
        let _ = Debugger.log("🖼️ ImagePreviewSheet.body: 开始构建视图，图片数量 = \(imageIds.count)，当前索引 = \(currentIndex)")
        #if os(macOS)
        // macOS: 使用单列布局避免侧边栏
        VStack(spacing: 0) {
            // 页码指示器
            if imageIds.count > 1 {
                Text("\(currentIndex + 1) / \(imageIds.count)")
                    .font(.headline)
                    .padding(.top, 8)
            }
            
            // 图片显示区域
            TabView(selection: $currentIndex) {
                ForEach(Array(imageIds.enumerated()), id: \.offset) { index, imageId in
                    VStack {
                        if let imageData = loadImage(imageId) {
                            if let nsImage = NSImage(data: imageData) {
                                let _ = Debugger.log("🖼️ 预览UI: 成功创建 NSImage[\(index)]，尺寸: \(nsImage.size)")
                                Image(nsImage: nsImage)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .padding()
                            } else {
                                Text("无法加载图片")
                                    .foregroundColor(.secondary)
                            }
                        } else {
                            Text("无法加载图片")
                                .foregroundColor(.secondary)
                        }
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))  // 隐藏默认指示器
        }
        .frame(minWidth: 600, minHeight: 400)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("关闭") {
                    dismiss()
                }
            }
            ToolbarItem(placement: .destructiveAction) {
                Button(role: .destructive) {
                    onDelete()
                    dismiss()
                } label: {
                    Label("删除当前", systemImage: "trash")
                }
            }
        }
        #elseif os(iOS)
        // iOS: 使用 NavigationView
        return NavigationView {
            VStack(spacing: 0) {
                // 图片显示区域
                TabView(selection: $currentIndex) {
                    ForEach(Array(imageIds.enumerated()), id: \.offset) { index, imageId in
                        VStack {
                            if let imageData = loadImage(imageId) {
                                if let uiImage = UIImage(data: imageData) {
                                    let _ = Debugger.log("🖼️ 预览UI: 成功创建 UIImage[\(index)]")
                                    Image(uiImage: uiImage)
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                } else {
                                    Text("无法加载图片")
                                        .foregroundColor(.secondary)
                                }
                            } else {
                                Text("无法加载图片")
                                    .foregroundColor(.secondary)
                            }
                        }
                        .tag(index)
                    }
                }
                .tabViewStyle(.page)
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                
                // 页码文字指示器
                if imageIds.count > 1 {
                    Text("\(currentIndex + 1) / \(imageIds.count)")
                        .font(.headline)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(Color(UIColor.systemBackground).opacity(0.9))
                }
            }
            .navigationTitle("图片预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) {
                        onDelete()
                        dismiss()
                    } label: {
                        Label("删除当前", systemImage: "trash")
                    }
                }
            }
        }
        #endif
    }
    
    /// 从文件系统加载图片
    private func loadImage(_ imageId: String) -> Data? {
        Debugger.log("🖼️ 预览加载: 开始加载图片 ID: \(imageId)")
        
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            Debugger.error("🖼️ 预览: 无法获取文件夹URL")
            return nil
        }
        
        Debugger.log("🖼️ 预览加载: 文件夹路径: \(folderURL.path)")
        
        let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
        Debugger.log("🖼️ 预览加载: 安全作用域访问: \(didStartAccessing)")
        defer {
            if didStartAccessing {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }
        
        let imageURL = folderURL.appendingPathComponent("img/\(imageId).png")
        Debugger.log("🖼️ 预览加载: 图片完整路径: \(imageURL.path)")
        
        // 检查文件是否存在
        let fileManager = FileManager.default
        let fileExists = fileManager.fileExists(atPath: imageURL.path)
        Debugger.log("🖼️ 预览加载: 文件存在: \(fileExists)")
        
        do {
            let data = try Data(contentsOf: imageURL)
            Debugger.success("🖼️ 预览: 成功加载图片 \(imageId).png, 大小: \(data.count) 字节")
            return data
        } catch {
            Debugger.error("🖼️ 预览: 加载图片失败: \(error.localizedDescription)")
            Debugger.error("🖼️ 预览: 错误详情: \(error)")
            return nil
        }
    }
}

#Preview {
    RecordFormView(refreshTrigger: 0)
}

