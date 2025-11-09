//
//  Config.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/10/6.
//

import Foundation

class Config: ObservableObject {
    static let shared = Config()
    
    @Published var selectedFilePath: String? {
        didSet {
            Debugger.log("selectedFilePath发生变化")
            Debugger.log("旧值: \(oldValue ?? "nil")")
            Debugger.log("新值: \(selectedFilePath ?? "nil")")
            saveFilePath()
        }
    }
    
    // 文件夹路径
    @Published var selectedFolderPath: String? {
        didSet {
            Debugger.log("selectedFolderPath发生变化")
            Debugger.log("旧值: \(oldValue ?? "nil")")
            Debugger.log("新值: \(selectedFolderPath ?? "nil")")
            saveFolderPath()
        }
    }
    
    // iOS: 保存文件URL的bookmark数据，用于持久化安全作用域访问
    @Published var fileBookmarkData: Data?
    
    // iOS: 保存文件夹URL的bookmark数据
    @Published var folderBookmarkData: Data?
    
    private let filePathKey = "selectedFilePath"
    private let bookmarkKey = "fileBookmarkData"
    private let folderPathKey = "selectedFolderPath"
    private let folderBookmarkKey = "folderBookmarkData"
    
    private init() {
        Debugger.log("初始化Config...")
        loadFilePath()
        loadFolderPath()
    }
    
    private func saveFilePath() {
        if let path = selectedFilePath {
            Debugger.log("保存文件路径到UserDefaults: \(path)")
            UserDefaults.standard.set(path, forKey: filePathKey)
            
            // iOS: 同时保存bookmark数据
            #if os(iOS)
            if let bookmarkData = fileBookmarkData {
                Debugger.log("保存文件bookmark数据，大小: \(bookmarkData.count) 字节")
                UserDefaults.standard.set(bookmarkData, forKey: bookmarkKey)
            }
            #endif
            
            UserDefaults.standard.synchronize()
            Debugger.success("文件路径已保存到UserDefaults")
            
            // 验证保存
            if let saved = UserDefaults.standard.string(forKey: filePathKey) {
                Debugger.log("验证：从UserDefaults读取到: \(saved)")
            }
        } else {
            Debugger.log("清除UserDefaults中的文件路径和bookmark")
            UserDefaults.standard.removeObject(forKey: filePathKey)
            UserDefaults.standard.removeObject(forKey: bookmarkKey)
            UserDefaults.standard.synchronize()
            fileBookmarkData = nil
        }
    }
    
    private func loadFilePath() {
        Debugger.log("从UserDefaults加载文件路径...")
        
        #if os(iOS)
        // iOS: 先尝试从bookmark恢复
        if let bookmarkData = UserDefaults.standard.data(forKey: bookmarkKey) {
            Debugger.log("发现bookmark数据，尝试恢复文件访问")
            do {
                var isStale = false
                let url = try URL(resolvingBookmarkData: bookmarkData, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale)
                
                if isStale {
                    Debugger.log("⚠️ Bookmark已过期，但尝试继续使用")
                }
                
                Debugger.success("从bookmark恢复URL成功: \(url.path)")
                fileBookmarkData = bookmarkData
                selectedFilePath = url.path
                return
            } catch {
                Debugger.error("从bookmark恢复失败: \(error.localizedDescription)")
                UserDefaults.standard.removeObject(forKey: bookmarkKey)
            }
        }
        #endif
        
        if let path = UserDefaults.standard.string(forKey: filePathKey) {
            Debugger.log("从UserDefaults读取到: \(path)")
            
            // 检查路径是否有效（不是临时Inbox目录）
            if path.contains("/tmp/") || path.contains("-Inbox/") {
                Debugger.log("⚠️ 检测到无效的临时路径，清除")
                UserDefaults.standard.removeObject(forKey: filePathKey)
                UserDefaults.standard.synchronize()
                selectedFilePath = nil
            } else {
                // 检查文件是否存在
                let fileManager = Foundation.FileManager.default
                if fileManager.fileExists(atPath: path) {
                    Debugger.success("路径有效，文件存在: \(path)")
                    selectedFilePath = path
                } else {
                    Debugger.log("⚠️ 文件不存在，清除路径")
                    UserDefaults.standard.removeObject(forKey: filePathKey)
                    UserDefaults.standard.synchronize()
                    selectedFilePath = nil
                }
            }
        } else {
            Debugger.log("UserDefaults中没有保存的文件路径")
        }
    }
    
    func clearFilePath() {
        Debugger.log("清除文件路径")
        selectedFilePath = nil
        fileBookmarkData = nil
    }
    
    func clearFolderPath() {
        Debugger.log("清除文件夹路径")
        selectedFolderPath = nil
        folderBookmarkData = nil
    }
    
    // iOS: 根据bookmark获取可访问的URL
    func getAccessibleFileURL() -> URL? {
        #if os(iOS)
        guard let bookmarkData = fileBookmarkData else {
            Debugger.log("没有bookmark数据，使用路径创建URL")
            if let path = selectedFilePath {
                return URL(fileURLWithPath: path)
            }
            return nil
        }
        
        do {
            var isStale = false
            let url = try URL(resolvingBookmarkData: bookmarkData, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale)
            
            if isStale {
                Debugger.log("⚠️ Bookmark已过期，需要重新选择文件")
            }
            
            Debugger.log("从bookmark解析URL: \(url.path)")
            return url
        } catch {
            Debugger.error("从bookmark解析URL失败: \(error.localizedDescription)")
            return nil
        }
        #else
        // macOS: 直接使用路径
        if let path = selectedFilePath {
            return URL(fileURLWithPath: path)
        }
        return nil
        #endif
    }
    
    // iOS & macOS: 根据bookmark获取可访问的文件夹URL
    func getAccessibleFolderURL() -> URL? {
        guard let bookmarkData = folderBookmarkData else {
            Debugger.log("没有文件夹bookmark数据，使用路径创建URL")
            if let path = selectedFolderPath {
                return URL(fileURLWithPath: path)
            }
            return nil
        }
        
        do {
            var isStale = false
            
            #if os(iOS)
            let url = try URL(resolvingBookmarkData: bookmarkData, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale)
            #else
            // macOS: 使用 .withSecurityScope 选项
            let url = try URL(resolvingBookmarkData: bookmarkData, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale)
            #endif
            
            if isStale {
                Debugger.log("⚠️ 文件夹Bookmark已过期，需要重新选择")
            }
            
            Debugger.log("从bookmark解析文件夹URL: \(url.path)")
            return url
        } catch {
            Debugger.error("从bookmark解析文件夹URL失败: \(error.localizedDescription)")
            // 失败时尝试使用路径
            if let path = selectedFolderPath {
                Debugger.log("尝试使用路径创建URL: \(path)")
                return URL(fileURLWithPath: path)
            }
            return nil
        }
    }
    
    // MARK: - 文件夹路径管理
    
    private func saveFolderPath() {
        if let path = selectedFolderPath {
            Debugger.log("保存文件夹路径到UserDefaults: \(path)")
            UserDefaults.standard.set(path, forKey: folderPathKey)
            
            // iOS & macOS: 同时保存bookmark数据
            if let bookmarkData = folderBookmarkData {
                Debugger.log("保存文件夹bookmark数据，大小: \(bookmarkData.count) 字节")
                UserDefaults.standard.set(bookmarkData, forKey: folderBookmarkKey)
            }
            
            UserDefaults.standard.synchronize()
            Debugger.success("文件夹路径已保存到UserDefaults")
            
            // 验证保存
            if let saved = UserDefaults.standard.string(forKey: folderPathKey) {
                Debugger.log("验证：从UserDefaults读取到: \(saved)")
            }
        } else {
            Debugger.log("清除UserDefaults中的文件夹路径和bookmark")
            UserDefaults.standard.removeObject(forKey: folderPathKey)
            UserDefaults.standard.removeObject(forKey: folderBookmarkKey)
            UserDefaults.standard.synchronize()
            folderBookmarkData = nil
        }
    }
    
    private func loadFolderPath() {
        Debugger.log("从UserDefaults加载文件夹路径...")
        
        // iOS & macOS: 先尝试从bookmark恢复
        if let bookmarkData = UserDefaults.standard.data(forKey: folderBookmarkKey) {
            Debugger.log("发现文件夹bookmark数据，尝试恢复访问")
            do {
                var isStale = false
                
                #if os(iOS)
                let url = try URL(resolvingBookmarkData: bookmarkData, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale)
                #else
                // macOS: 使用 .withSecurityScope 选项
                let url = try URL(resolvingBookmarkData: bookmarkData, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale)
                #endif
                
                if isStale {
                    Debugger.log("⚠️ 文件夹Bookmark已过期，但尝试继续使用")
                }
                
                Debugger.success("从bookmark恢复文件夹URL成功: \(url.path)")
                folderBookmarkData = bookmarkData
                selectedFolderPath = url.path
                return
            } catch {
                Debugger.error("从bookmark恢复文件夹失败: \(error.localizedDescription)")
                UserDefaults.standard.removeObject(forKey: folderBookmarkKey)
            }
        }
        
        // 如果 bookmark 不存在或恢复失败，尝试使用路径
        if let path = UserDefaults.standard.string(forKey: folderPathKey) {
            Debugger.log("从UserDefaults读取到文件夹: \(path)")
            
            // 检查路径是否有效
            if path.contains("/tmp/") || path.contains("-Inbox/") {
                Debugger.log("⚠️ 检测到无效的临时路径，清除")
                UserDefaults.standard.removeObject(forKey: folderPathKey)
                UserDefaults.standard.synchronize()
                selectedFolderPath = nil
            } else {
                // 检查文件夹是否存在
                let fileManager = Foundation.FileManager.default
                var isDirectory: ObjCBool = false
                if fileManager.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue {
                    Debugger.success("文件夹路径有效: \(path)")
                    selectedFolderPath = path
                } else {
                    Debugger.log("⚠️ 文件夹不存在，清除路径")
                    UserDefaults.standard.removeObject(forKey: folderPathKey)
                    UserDefaults.standard.synchronize()
                    selectedFolderPath = nil
                }
            }
        } else {
            Debugger.log("UserDefaults中没有保存的文件夹路径")
        }
    }
}
