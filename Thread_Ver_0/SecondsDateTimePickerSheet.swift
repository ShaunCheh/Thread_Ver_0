//
//  SecondsDateTimePickerSheet.swift
//  Thread_Ver_0
//
//  iOS：自定义“秒级时间选择”弹窗
//  - 目的：替代系统 UIDatePicker（时间仅到分钟）在编辑页无法选择“秒”的限制
//  - 形态：日期（系统 DatePicker） + 时间（时/分/秒 + 可选 AM/PM）转盘
//

#if os(iOS)

import SwiftUI

struct SecondsDateTimePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: Date

    @State private var datePart: Date
    @State private var hour: Int
    @State private var minute: Int
    @State private var second: Int
    @State private var ampm: Int

    private let usesAMPM: Bool

    init(selection: Binding<Date>) {
        _selection = selection

        let d = selection.wrappedValue
        let cal = Calendar.current
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: d)

        let h24 = c.hour ?? 0
        let m = c.minute ?? 0
        let s = c.second ?? 0

        let usesAMPM = Self.systemUsesAMPM()
        self.usesAMPM = usesAMPM

        _datePart = State(initialValue: d)
        _minute = State(initialValue: m)
        _second = State(initialValue: s)

        if usesAMPM {
            let h12 = (h24 % 12 == 0) ? 12 : (h24 % 12)
            _hour = State(initialValue: h12)
            _ampm = State(initialValue: h24 >= 12 ? 1 : 0)
        } else {
            _hour = State(initialValue: h24)
            _ampm = State(initialValue: 0)
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                DatePicker(
                    "",
                    selection: $datePart,
                    displayedComponents: [.date]
                )
                .datePickerStyle(.compact)
                .labelsHidden()
                .padding(.top, 8)

                HStack(spacing: 0) {
                    Picker("时", selection: $hour) {
                        ForEach(hourRange, id: \.self) { v in
                            Text("\(v)").tag(v)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)

                    Picker("分", selection: $minute) {
                        ForEach(0..<60, id: \.self) { v in
                            Text(String(format: "%02d", v)).tag(v)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)

                    Picker("秒", selection: $second) {
                        ForEach(0..<60, id: \.self) { v in
                            Text(String(format: "%02d", v)).tag(v)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)

                    if usesAMPM {
                        Picker("", selection: $ampm) {
                            Text("AM").tag(0)
                            Text("PM").tag(1)
                        }
                        .pickerStyle(.wheel)
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 216)
                .clipped()

                Spacer(minLength: 0)
            }
            .navigationTitle("选择时间")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        commit()
                        dismiss()
                    }
                }
            }
        }
        .applySecondsPickerPreferredDetentsIfAvailable()
    }

    private var hourRange: [Int] {
        usesAMPM ? Array(1...12) : Array(0...23)
    }

    private func commit() {
        let cal = Calendar.current

        let hour24: Int = {
            if !usesAMPM { return hour }
            let h = hour % 12
            return ampm == 1 ? (h + 12) : h
        }()

        var comps = cal.dateComponents([.year, .month, .day], from: datePart)
        comps.hour = hour24
        comps.minute = minute
        comps.second = second

        if let d = cal.date(from: comps) {
            selection = d
        }
    }

    private static func systemUsesAMPM() -> Bool {
        let fmt = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? ""
        return fmt.contains("a")
    }
}

private extension View {
    @ViewBuilder
    func applySecondsPickerPreferredDetentsIfAvailable() -> some View {
        if #available(iOS 16.0, *) {
            self.presentationDetents([.height(360)])
        } else {
            self
        }
    }
}

#endif

