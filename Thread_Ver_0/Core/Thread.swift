import Foundation

struct Thread: Codable, Identifiable {
    let uuid: String
    let title: String
    let createdAt: String
    /// 父 Thread（用于构建树结构层级）。nil 表示根节点。
    /// 兼容旧数据：旧 Threads.json 不包含该字段时将自动解码为 nil。
    let parentUUID: String?
    
    var id: String { uuid }
}

// MARK: - Convenience Initializers
extension Thread {
    init(title: String, parentUUID: String? = nil, date: Date = Date()) {
        self.uuid = UUID().uuidString
        self.title = title
        self.createdAt = ThreadFormatters.storageFormatter.string(from: date)
        self.parentUUID = parentUUID
    }
    
    var createdDate: Date? {
        ThreadFormatters.storageFormatter.date(from: createdAt)
    }
}

// MARK: - Date Helpers
private enum ThreadFormatters {
    static let storageFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter
    }()
}

// MARK: - Thread Store
enum ThreadStoreError: LocalizedError {
    case folderNotSelected
    case folderURLUnavailable
    case readFailed(Error)
    case decodeFailed(Error)
    case encodeFailed(Error)
    case writeFailed(Error)
    
    var errorDescription: String? {
        switch self {
        case .folderNotSelected:
            return "未选择文件夹"
        case .folderURLUnavailable:
            return "无法获取文件夹访问权限"
        case .readFailed(let error):
            return "读取 Threads.json 失败: \(error.localizedDescription)"
        case .decodeFailed(let error):
            return "解析 Threads.json 失败: \(error.localizedDescription)"
        case .encodeFailed(let error):
            return "编码 Thread 数据失败: \(error.localizedDescription)"
        case .writeFailed(let error):
            return "写入 Threads.json 失败: \(error.localizedDescription)"
        }
    }
}

enum ThreadStore {
    private static let fileName = "Threads.json"
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()
    private static let decoder = JSONDecoder()
    
    // MARK: - App Group sync (for Widget)
    private static let appGroupSuiteName = "group.shauncheh.Thread-Ver-0"
    private static let appGroupThreadsKey = "sharedThreadsJSON"
    
    private static func syncThreadsToAppGroup(_ threads: [Thread]) {
        guard let defaults = UserDefaults(suiteName: appGroupSuiteName) else {
            Debugger.error("🧵 ThreadStore: 无法获取 AppGroup UserDefaults: \(appGroupSuiteName)")
            return
        }
        do {
            let data = try encoder.encode(threads)
            defaults.set(data, forKey: appGroupThreadsKey)
            Debugger.log("🧵 ThreadStore: 已同步 threads 到 AppGroup（\(threads.count) 条）")
        } catch {
            Debugger.error("🧵 ThreadStore: 同步 threads 到 AppGroup 失败: \(error.localizedDescription)")
        }
    }
    
    /// 读取所有 Thread
    static func loadThreads() -> Result<[Thread], ThreadStoreError> {
        guard Config.shared.selectedFolderPath != nil else {
            Debugger.error("🧵 ThreadStore: 未选择文件夹")
            return .failure(.folderNotSelected)
        }
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            Debugger.error("🧵 ThreadStore: 无法获取文件夹URL")
            return .failure(.folderURLUnavailable)
        }
        
        let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }
        
        let fileURL = folderURL.appendingPathComponent(fileName)
        let fileManager = FileManager.default
        
        guard fileManager.fileExists(atPath: fileURL.path) else {
            Debugger.log("🧵 ThreadStore: 文件不存在，返回空数组")
            syncThreadsToAppGroup([])
            return .success([])
        }
        
        do {
            let data = try Data(contentsOf: fileURL)
            if data.isEmpty {
                syncThreadsToAppGroup([])
                return .success([])
            }
            let threads = try decoder.decode([Thread].self, from: data)
            Debugger.success("🧵 ThreadStore: 成功读取 \(threads.count) 条线程")
            syncThreadsToAppGroup(threads)
            return .success(threads)
        } catch let error as DecodingError {
            Debugger.error("🧵 ThreadStore: 解码失败 \(error)")
            return .failure(.decodeFailed(error))
        } catch {
            Debugger.error("🧵 ThreadStore: 读取失败 \(error)")
            return .failure(.readFailed(error))
        }
    }
    
    /// 追加 Thread 并写入文件
    static func append(thread: Thread) -> Result<Void, ThreadStoreError> {
        guard Config.shared.selectedFolderPath != nil else {
            Debugger.error("🧵 ThreadStore: 未选择文件夹，无法写入")
            return .failure(.folderNotSelected)
        }
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            Debugger.error("🧵 ThreadStore: 无法获取文件夹URL")
            return .failure(.folderURLUnavailable)
        }
        
        let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }
        
        let fileURL = folderURL.appendingPathComponent(fileName)
        let fileManager = FileManager.default
        
        var threads: [Thread] = []
        if fileManager.fileExists(atPath: fileURL.path) {
            do {
                let data = try Data(contentsOf: fileURL)
                if !data.isEmpty {
                    threads = try decoder.decode([Thread].self, from: data)
                }
            } catch let error as DecodingError {
                Debugger.error("🧵 ThreadStore: 解码失败 \(error)")
                return .failure(.decodeFailed(error))
            } catch {
                Debugger.error("🧵 ThreadStore: 读取失败 \(error)")
                return .failure(.readFailed(error))
            }
        }
        
        threads.append(thread)
        
        do {
            let data = try encoder.encode(threads)
            try data.write(to: fileURL, options: .atomic)
            Debugger.success("🧵 ThreadStore: 已写入 Threads.json，当前共 \(threads.count) 条")
            syncThreadsToAppGroup(threads)
            return .success(())
        } catch let error as EncodingError {
            Debugger.error("🧵 ThreadStore: 编码失败 \(error)")
            return .failure(.encodeFailed(error))
        } catch {
            Debugger.error("🧵 ThreadStore: 写入失败 \(error)")
            return .failure(.writeFailed(error))
        }
    }
    
    /// 创建并保存 Thread
    static func createThread(title: String, parentUUID: String? = nil, date: Date = Date()) -> Result<Thread, ThreadStoreError> {
        let newThread = Thread(title: title, parentUUID: parentUUID, date: date)
        switch append(thread: newThread) {
        case .success:
            return .success(newThread)
        case .failure(let error):
            return .failure(error)
        }
    }
}