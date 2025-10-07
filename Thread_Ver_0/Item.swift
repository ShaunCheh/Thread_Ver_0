//
//  Item.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/10/7.
//

import SwiftUI

/// Item - 使用Core Graphics自绘制的Record展示组件
/// 仅显示Record的detail字段
struct Item: View {
    let record: Record
    
    var body: some View {
        Canvas { context, size in
            // 绘制背景
            let rect = CGRect(origin: .zero, size: size)
            let path = Path(roundedRect: rect, cornerRadius: 8)
            context.fill(path, with: .color(.gray.opacity(0.1)))
            
            // 绘制边框
            context.stroke(
                path,
                with: .color(.gray.opacity(0.3)),
                lineWidth: 1
            )
            
            // 绘制detail文本
            let detailText = Text(record.detail)
                .font(.body)
                .foregroundColor(.primary)
            
            context.draw(
                detailText,
                in: CGRect(
                    x: 12,
                    y: 12,
                    width: size.width - 24,
                    height: size.height - 24
                )
            )
        }
        .frame(height: 60)
        .onAppear {
            Debugger.log("📋 Item绘制: \(record.detail.prefix(30))...")
        }
    }
}

#Preview {
    Item(record: Record(type: .cue, detail: "这是一个测试记录的详细内容"))
        .padding()
}
