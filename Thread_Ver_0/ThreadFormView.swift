import SwiftUI

struct ThreadFormView: View {
    @ObservedObject private var config = Config.shared
    
    @State private var titleText: String = ""
    @State private var threads: [Thread] = []
    @State private var isLoading: Bool = false
    @State private var statusMessage: StatusMessage?
    
    private enum StatusMessage: Equatable {
        case info(String)
        case success(String)
        case error(String)
        
        var text: String {
            switch self {
            case .info(let message), .success(let message), .error(let message):
                return message
            }
        }
        
        var color: Color {
            switch self {
            case .info:
                return .secondary
            case .success:
                return .green
            case .error:
                return .red
            }
        }
    }
    
    var body: some View {
        VStack(spacing: 20) {
            headerSection
            inputSection
            actionButtons
            statusSection
            threadListSection
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 520)
        #endif
        .onAppear {
            loadThreads()
        }
    }
    
    private var headerSection: some View {
        VStack(spacing: 8) {
            Text("Thread 信息")
                .font(.title)
                .fontWeight(.bold)
            Text("填写线程标题并保存到当前选择的文件夹。")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
    }
    
    private var inputSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("标题")
                .font(.headline)
            TextField("请输入 Thread 标题", text: $titleText)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .disabled(isLoading)
        }
    }
    
    private var actionButtons: some View {
        HStack {
            Button(action: saveThread) {
                Label("保存 Thread", systemImage: "tray.and.arrow.down.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isLoading || titleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            
            Button(action: loadThreads) {
                Label("刷新列表", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(isLoading)
        }
    }
    
    private var statusSection: some View {
        Group {
            if isLoading {
                ProgressView("处理中…")
            } else if let status = statusMessage {
                Text(status.text)
                    .font(.footnote)
                    .foregroundColor(status.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    
    private var threadListSection: some View {
        Group {
            if config.selectedFolderPath == nil {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "folder.badge.questionmark")
                        .font(.system(size: 40))
                        .foregroundColor(.orange)
                    Text("未选择文件夹")
                        .font(.headline)
                    Text("请先在“文件”页选择目标文件夹。")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
            } else if threads.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.system(size: 40))
                        .foregroundColor(.gray)
                    Text("暂无 Thread")
                        .font(.headline)
                    Text("保存后会出现在列表中。")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
            } else {
                List(threads) { thread in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(thread.title)
                            .font(.headline)
                        Text(displayDate(for: thread))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .listStyle(.inset)
            }
        }
    }
    
    private func displayDate(for thread: Thread) -> String {
        if let date = thread.createdDate {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .medium
            return formatter.string(from: date)
        }
        return thread.createdAt
    }
    
    private func saveThread() {
        let trimmed = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            statusMessage = .error("标题不能为空")
            return
        }
        guard config.selectedFolderPath != nil else {
            statusMessage = .error("请先选择文件夹")
            return
        }
        
        isLoading = true
        statusMessage = nil
        
        DispatchQueue.global(qos: .userInitiated).async {
            let result = ThreadStore.createThread(title: trimmed)
            let reloadResult = ThreadStore.loadThreads()
            
            DispatchQueue.main.async {
                self.isLoading = false
                switch result {
                case .success:
                    self.titleText = ""
                    self.statusMessage = .success("Thread 已保存")
                case .failure(let error):
                    self.statusMessage = .error(error.localizedDescription)
                }
                
                if case .success(let loaded) = reloadResult {
                    self.threads = loaded
                } else if case .failure(let loadError) = reloadResult {
                    self.statusMessage = .error(loadError.localizedDescription)
                }
            }
        }
    }
    
    private func loadThreads() {
        guard config.selectedFolderPath != nil else {
            threads = []
            statusMessage = .error("请先选择文件夹")
            return
        }
        
        isLoading = true
        statusMessage = nil
        
        DispatchQueue.global(qos: .userInitiated).async {
            let result = ThreadStore.loadThreads()
            DispatchQueue.main.async {
                self.isLoading = false
                switch result {
                case .success(let loaded):
                    self.threads = loaded
                    if loaded.isEmpty {
                        self.statusMessage = .info("暂无 Thread 记录")
                    } else {
                        self.statusMessage = nil
                    }
                case .failure(let error):
                    self.threads = []
                    self.statusMessage = .error(error.localizedDescription)
                }
            }
        }
    }
}

#Preview {
    ThreadFormView()
}

