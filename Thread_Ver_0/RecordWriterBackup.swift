//
//  RecordWriterBackup.swift
//  Thread_Ver_0
//
//  这是最初版本的简单实现
//  没有bookmark，没有安全作用域资源访问
//  iOS上将文件复制到Documents目录
//

import Foundation

// MARK: - 最初的简单版本

class RecordFileWriterSimple {
    
    /// 最简单的文件写入实现
    /// 假设filePath已经是可访问的路径（iOS上是Documents目录中的副本）
    static func appendRecordSimple(_ record: Record, to filePath: String) -> Result<Void, RecordError> {
        print("📝 简单写入 - 文件路径: \(filePath)")
        
        // 1. 生成JSON
        guard let jsonString = record.toJSONString() else {
            return .failure(.encodingFailed)
        }
        
        // 2. 直接创建URL
        let fileURL = URL(fileURLWithPath: filePath)
        
        // 3. 读取现有内容
        let fileManager = Foundation.FileManager.default
        var content = ""
        
        do {
            if fileManager.fileExists(atPath: filePath) {
                content = try String(contentsOf: fileURL, encoding: .utf8)
                if !content.isEmpty && !content.hasSuffix("\n") {
                    content += "\n"
                }
            }
            
            // 4. 追加新记录
            content += jsonString + "\n"
            
            // 5. 直接写入 - 没有安全作用域访问
            try content.write(to: fileURL, atomically: true, encoding: .utf8)
            
            print("✅ 简单写入成功")
            return .success(())
            
        } catch {
            print("❌ 简单写入失败: \(error)")
            return .failure(.writeFailed(error))
        }
    }
    
    enum RecordError: LocalizedError {
        case encodingFailed
        case writeFailed(Error)
        
        var errorDescription: String? {
            switch self {
            case .encodingFailed:
                return "无法编码记录"
            case .writeFailed(let error):
                return "写入失败: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - iOS文件复制方式（最初的DocumentPicker实现）

#if os(iOS)
import SwiftUI
import UIKit

/// 最初的iOS实现：将文件复制到Documents目录
struct DocumentPickerSimple: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    var onDocumentPicked: (URL) -> Void
    
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        // asCopy: true - 将文件复制到应用的临时目录
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: DocumentPickerSimple
        
        init(_ parent: DocumentPickerSimple) {
            self.parent = parent
        }
        
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            
            print("📱 简单版本 - 选中文件: \(url.path)")
            
            // 最初的简单实现：
            // 1. 文件已经被复制到临时Inbox目录（因为asCopy: true）
            // 2. 再次复制到Documents目录
            let fileManager = Foundation.FileManager.default
            guard let documentsDirectory = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
                print("❌ 无法获取Documents目录")
                parent.isPresented = false
                return
            }
            
            let fileName = url.lastPathComponent
            let destinationURL = documentsDirectory.appendingPathComponent(fileName)
            
            print("📱 简单版本 - 复制到Documents: \(destinationURL.path)")
            
            do {
                // 如果已存在，先删除
                if fileManager.fileExists(atPath: destinationURL.path) {
                    try fileManager.removeItem(at: destinationURL)
                }
                
                // 复制文件
                try fileManager.copyItem(at: url, to: destinationURL)
                
                print("✅ 简单版本 - 复制成功")
                
                // 返回Documents中的路径
                parent.onDocumentPicked(destinationURL)
                
            } catch {
                print("❌ 简单版本 - 复制失败: \(error)")
            }
            
            parent.isPresented = false
        }
        
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            parent.isPresented = false
        }
    }
}
#endif

// MARK: - 对比说明

/*
 
 ============================================
 最初的简单实现 vs 当前的Bookmark实现
 ============================================
 
 ## 最初的简单实现（这个文件）
 
 ### iOS流程：
 1. UIDocumentPicker with asCopy: true
 2. 文件被复制到临时Inbox
 3. 再次复制到Documents目录
 4. 保存Documents路径到Config
 5. 写入时直接访问Documents中的副本
 
 ### 特点：
 ✅ 简单直接
 ✅ 不需要处理安全作用域
 ✅ 文件在应用控制范围内
 ❌ 创建了文件副本（占用空间）
 ❌ 修改不会反映到原始文件
 ❌ 不支持跨设备同步
 
 ### 代码要点：
 ```swift
 // 1. 简单的文件写入
 let fileURL = URL(fileURLWithPath: filePath)
 try content.write(to: fileURL, atomically: true, encoding: .utf8)
 
 // 2. iOS复制文件
 let picker = UIDocumentPickerViewController(..., asCopy: true)
 try fileManager.copyItem(at: url, to: documentsURL)
 ```
 
 ============================================
 
 ## 当前的Bookmark实现
 
 ### iOS流程：
 1. UIDocumentPicker with asCopy: false
 2. 创建bookmark保存访问权限
 3. 保存原始文件路径和bookmark
 4. 写入时：
    - 从bookmark恢复URL
    - startAccessingSecurityScopedResource()
    - 访问原始文件
    - stopAccessingSecurityScopedResource()
 
 ### 特点：
 ✅ 直接修改原始文件
 ✅ 支持iCloud同步
 ✅ 不占用额外空间
 ✅ 跨设备访问
 ❌ 实现相对复杂
 ❌ 需要处理安全作用域
 ❌ bookmark可能过期
 
 ### 代码要点：
 ```swift
 // 1. 创建bookmark
 let bookmarkData = try url.bookmarkData(...)
 
 // 2. 从bookmark恢复
 let url = try URL(resolvingBookmarkData: bookmarkData, ...)
 
 // 3. 安全作用域访问
 url.startAccessingSecurityScopedResource()
 defer { url.stopAccessingSecurityScopedResource() }
 try content.write(to: url, ...)
 ```
 
 ============================================
 
 ## 为什么要改进？
 
 最初实现的问题：
 1. **权限错误** - 临时Inbox目录权限受限（Code 513）
 2. **用户困惑** - 修改的不是原始文件
 3. **空间浪费** - 双份存储
 4. **同步问题** - iCloud修改不可见
 
 改进后的优势：
 1. ✅ 符合用户期望
 2. ✅ 充分利用iCloud
 3. ✅ 节省存储空间
 4. ✅ 跨设备工作
 
 ============================================
 
 ## 何时使用简单实现？
 
 如果你的应用：
 - 只需要在应用内管理数据
 - 不需要用户看到修改的原始文件
 - 不需要跨设备同步
 - 想要更简单的实现
 
 则简单实现就足够了。
 
 但如果需要直接操作用户的iCloud Drive文件，
 就必须使用bookmark + 安全作用域资源访问。
 
 ============================================
 
 */


