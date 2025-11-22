import SwiftUI

/// 记录编辑面板（系统 Sheet 容器）
/// 文件路径：Thread_Ver_0/RecordEditSheet.swift
/// 用途：在点击橙色圆圈后弹出，用于编辑该条 Record 的基础信息（仅演示：类型与详情）。
struct RecordEditSheet: View {
    let record: Record
    let onDone: () -> Void
    
    @Environment(\.dismiss) private var dismiss
    
    @State private var selectedType: Record.RecordType
    @State private var detailText: String
    
    init(record: Record, onDone: @escaping () -> Void) {
        self.record = record
        self.onDone = onDone
        _selectedType = State(initialValue: record.type)
        _detailText = State(initialValue: record.detail)
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("基本信息")) {
                    HStack {
                        Text("UUID")
                        Spacer()
                        Text(record.uuid)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    HStack {
                        Text("时间")
                        Spacer()
                        Text(record.time)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    Picker("类型", selection: $selectedType) {
                        Text("cue").tag(Record.RecordType.cue)
                        Text("move").tag(Record.RecordType.move)
                    }
                    TextField("详情", text: $detailText, axis: .vertical)
                        .lineLimit(3, reservesSpace: true)
                }
                
                Section(header: Text("Thread 关联（只读预览）")) {
                    if let refs = record.threadRefs, !refs.isEmpty {
                        ForEach(refs, id: \.self) { ref in
                            Text(ref).font(.footnote)
                        }
                    } else {
                        Text("未关联 Thread").foregroundColor(.secondary)
                    }
                }
                
                Section(header: Text("附件（只读预览）")) {
                    if let imgs = record.attachments, !imgs.isEmpty {
                        Text("\(imgs.count) 张图片").foregroundColor(.secondary)
                    } else {
                        Text("无附件").foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("编辑记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        // 这里仅演示 UI；若需保存回文件，请在回调中处理持久化
                        Debugger.log("🧵 编辑提交：uuid=\(record.uuid) type=\(selectedType.rawValue) detailLen=\(detailText.count)")
                        onDone()
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    let sample = Record(type: .cue, detail: "示例详情", attachments: nil, threadRefs: nil)
    return RecordEditSheet(record: sample) {}
}

