//
//  FileManager.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/10/6.
//

import SwiftUI
#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

struct FilePickerManager {
    
    #if os(macOS)
    /// macOS: 打开文件选择器，让用户选择文件
    /// - Returns: 返回选中的文件路径，如果用户取消则返回nil
    static func selectFile() -> String? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.message = "请选择一个文件"
        
        let response = panel.runModal()
        
        if response == .OK, let url = panel.url {
            return url.path
        }
        
        return nil
    }
    
    /// 打开文件选择器并保存到Config
    static func selectAndSaveFile() {
        if let path = selectFile() {
            print("selected file path: \(path)")
            Config.shared.selectedFilePath = path
        }
    }
    
    /// macOS: 打开文件夹选择器，让用户选择文件夹
    /// - Returns: 返回选中的文件夹路径，如果用户取消则返回nil
    static func selectFolder() -> String? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = "请选择一个文件夹"
        panel.prompt = "选择"
        
        let response = panel.runModal()
        
        if response == .OK, let url = panel.url {
            Debugger.log("💻 macOS选择器返回文件夹URL: \(url.absoluteString)")
            Debugger.log("💻 文件夹路径: \(url.path)")
            
            // 创建 security-scoped bookmark
            do {
                Debugger.log("💻 开始创建文件夹bookmark...")
                let bookmarkData = try url.bookmarkData(
                    options: .withSecurityScope,
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
                
                Debugger.success("💻 文件夹Bookmark创建成功，大小: \(bookmarkData.count) 字节")
                
                // 验证文件夹可访问
                let fileManager = Foundation.FileManager.default
                var isDirectory: ObjCBool = false
                if fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue {
                    Debugger.success("💻 文件夹可访问: \(url.path)")
                } else {
                    Debugger.error("💻 选择的不是有效的文件夹")
                }
                
                // 保存 bookmark 到 Config
                Config.shared.folderBookmarkData = bookmarkData
                Debugger.log("💻 文件夹bookmark已保存到Config")
                
                return url.path
            } catch {
                Debugger.error("💻 创建文件夹bookmark失败: \(error.localizedDescription)")
                Debugger.error("💻 错误详情: \(error)")
                
                // 即使 bookmark 创建失败，也尝试使用路径
                Debugger.log("💻 尝试使用路径方式...")
                Config.shared.folderBookmarkData = nil
                return url.path
            }
        }
        
        return nil
    }
    
    /// 打开文件夹选择器并保存到Config
    static func selectAndSaveFolder() {
        if let path = selectFolder() {
            Debugger.log("💻 选择的文件夹路径: \(path)")
            Config.shared.selectedFolderPath = path
        }
    }
    #endif
}

#if os(iOS)
/// iOS: 文档选择器的SwiftUI包装器
struct DocumentPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    var onDocumentPicked: (URL) -> Void
    var selectFolders: Bool = false  // 是否选择文件夹
    
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker: UIDocumentPickerViewController
        
        if selectFolders {
            // 选择文件夹模式
            picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        } else {
            // 选择文件模式
            picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: false)
        }
        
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
        let parent: DocumentPicker
        
        init(_ parent: DocumentPicker) {
            self.parent = parent
        }
        
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { 
                Debugger.error("未选择任何文件或文件夹")
                return 
            }
            
            let itemType = parent.selectFolders ? "文件夹" : "文件"
            Debugger.log("📱 iOS选择器返回\(itemType)URL: \(url.absoluteString)")
            Debugger.log("📱 URL路径: \(url.path)")
            Debugger.log("📱 名称: \(url.lastPathComponent)")
            
            // 开始访问安全作用域资源
            let didStartAccessing = url.startAccessingSecurityScopedResource()
            Debugger.log("📱 安全作用域资源访问: \(didStartAccessing)")
            
            defer {
                if didStartAccessing {
                    url.stopAccessingSecurityScopedResource()
                    Debugger.log("📱 停止安全作用域资源访问")
                }
            }
            
            do {
                // 创建bookmark数据以持久化访问权限
                Debugger.log("📱 开始创建bookmark...")
                let bookmarkData = try url.bookmarkData(
                    options: [],
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
                
                Debugger.success("📱 Bookmark创建成功，大小: \(bookmarkData.count) 字节")
                
                // 验证路径可访问
                let fileManager = Foundation.FileManager.default
                var isDirectory: ObjCBool = false
                if fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) {
                    if parent.selectFolders {
                        if isDirectory.boolValue {
                            Debugger.success("📱 文件夹可访问: \(url.path)")
                        } else {
                            Debugger.error("📱 选择的不是文件夹")
                        }
                    } else {
                        Debugger.success("📱 文件可访问: \(url.path)")
                    }
                } else {
                    Debugger.error("📱 路径不可访问")
                }
                
                // 保存bookmark到Config
                Config.shared.fileBookmarkData = bookmarkData
                
                // 返回原始URL
                parent.onDocumentPicked(url)
                
            } catch {
                Debugger.error("📱 创建bookmark失败: \(error.localizedDescription)")
                Debugger.error("📱 错误详情: \(error)")
                
                // 即使bookmark创建失败，也尝试使用路径
                Debugger.log("📱 尝试使用路径方式...")
                Config.shared.fileBookmarkData = nil
                parent.onDocumentPicked(url)
            }
            
            parent.isPresented = false
        }
        
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            let itemType = parent.selectFolders ? "文件夹" : "文件"
            Debugger.log("用户取消了\(itemType)选择")
            parent.isPresented = false
        }
    }
}

/// iOS: 文件夹选择器的便捷包装
struct FolderPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    var onFolderPicked: (URL) -> Void
    
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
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
        let parent: FolderPicker
        
        init(_ parent: FolderPicker) {
            self.parent = parent
        }
        
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else {
                Debugger.error("未选择任何文件夹")
                return
            }
            
            Debugger.log("📱 iOS文件夹选择器返回URL: \(url.absoluteString)")
            Debugger.log("📱 文件夹路径: \(url.path)")
            Debugger.log("📱 文件夹名: \(url.lastPathComponent)")
            
            // 开始访问安全作用域资源
            let didStartAccessing = url.startAccessingSecurityScopedResource()
            Debugger.log("📱 文件夹安全作用域资源访问: \(didStartAccessing)")
            
            defer {
                if didStartAccessing {
                    url.stopAccessingSecurityScopedResource()
                    Debugger.log("📱 停止文件夹安全作用域资源访问")
                }
            }
            
            do {
                // 创建bookmark数据以持久化访问权限
                Debugger.log("📱 开始创建文件夹bookmark...")
                let bookmarkData = try url.bookmarkData(
                    options: [],
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
                
                Debugger.success("📱 文件夹Bookmark创建成功，大小: \(bookmarkData.count) 字节")
                
                // 验证文件夹可访问
                let fileManager = Foundation.FileManager.default
                var isDirectory: ObjCBool = false
                if fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue {
                    Debugger.success("📱 文件夹可访问: \(url.path)")
                } else {
                    Debugger.error("📱 选择的不是有效的文件夹")
                }
                
                // 保存bookmark到Config
                Config.shared.folderBookmarkData = bookmarkData
                Debugger.log("📱 文件夹bookmark数据: \(bookmarkData)")
                
                // 返回原始URL
                parent.onFolderPicked(url)
                
            } catch {
                Debugger.error("📱 创建文件夹bookmark失败: \(error.localizedDescription)")
                Debugger.error("📱 错误详情: \(error)")
                
                // 即使bookmark创建失败，也尝试使用路径
                Debugger.log("📱 尝试使用路径方式...")
                Config.shared.folderBookmarkData = nil
                parent.onFolderPicked(url)
            }
            
            parent.isPresented = false
        }
        
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            Debugger.log("用户取消了文件夹选择")
            parent.isPresented = false
        }
    }
}
#endif
