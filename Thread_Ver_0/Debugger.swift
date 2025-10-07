import Foundation

public final class Debugger {
    static func log(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
        let fileName = (file as NSString).lastPathComponent
        print("🔍 [\(fileName):\(line)] \(function) - \(message)")
    }
    
    static func error(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
        let fileName = (file as NSString).lastPathComponent
        print("❌ [\(fileName):\(line)] \(function) - ERROR: \(message)")
    }
    
    static func success(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
        let fileName = (file as NSString).lastPathComponent
        print("✅ [\(fileName):\(line)] \(function) - \(message)")
    }
}