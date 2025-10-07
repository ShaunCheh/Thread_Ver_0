//
//  ItemList.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/10/7.
//

import SwiftUI

/// ItemList - 由Item组成的列表视图
struct ItemList: View {
    let records: [Record]
    
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(records, id: \.uuid) { record in
                    Item(record: record)
                }
            }
            .padding()
        }
        .onAppear {
            Debugger.log("📋 ItemList显示，记录数: \(records.count)")
            for (index, record) in records.enumerated() {
                Debugger.log("📋 Item[\(index)]: \(record.detail.prefix(30))...")
            }
        }
    }
}

#Preview {
    let sampleRecords = [
        Record(type: .cue, detail: "第一条记录"),
        Record(type: .move, detail: "第二条记录"),
        Record(type: .cue, detail: "第三条记录，这是一个比较长的内容，用来测试显示效果")
    ]
    
    ItemList(records: sampleRecords)
}
