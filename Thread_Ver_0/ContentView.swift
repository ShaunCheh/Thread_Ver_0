//
//  ContentView.swift
//  Thread_Ver_0
//
//  Created by Shaun on 2025/10/6.
//

import SwiftUI

struct ContentView: View {
    // 选中的Tab及记录页刷新计数
    private enum MainTab: Hashable { case record, list, checkin, viewer, thread, files }
    @State private var selectedTab: MainTab = .record
    @State private var recordRefreshTick: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            RecordFormView(refreshTrigger: recordRefreshTick)
                .tabItem {
                    Label("记录", systemImage: "square.and.pencil")
                }
                .tag(MainTab.record)
            
            RecordList()
                .tabItem {
                    Label("列表", systemImage: "list.bullet")
                }
                .tag(MainTab.list)
            
            CheckInBoardView()
                .tabItem {
                    Label("打卡", systemImage: "checkmark.circle")
                }
                .tag(MainTab.checkin)
            
            FileViewerView()
                .tabItem {
                    Label("查看", systemImage: "doc.text")
                }
                .tag(MainTab.viewer)
            
            ThreadFormView()
                .tabItem {
                    Label("Thread", systemImage: "text.badge.plus")
                }
                .tag(MainTab.thread)
            
            FileManagerView()
                .tabItem {
                    Label("文件", systemImage: "folder.fill")
                }
                .tag(MainTab.files)
        }
        .onChange(of: selectedTab) { newValue in
            if newValue == .record {
                // 每次切换回记录页，触发一次刷新信号
                recordRefreshTick &+= 1
            }
        }
    }
}

// MARK: - File Manager View
struct FileManagerView: View {
    @ObservedObject var config = Config.shared
    
    #if os(iOS)
    @State private var showingFilePicker = false
    @State private var showingFolderPicker = false
    #endif
    
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "doc.fill")
                .imageScale(.large)
                .foregroundStyle(.tint)
                .font(.system(size: 50))
            
            Text("文件管理器")
                .font(.title)
                .fontWeight(.bold)
            
            if let filePath = config.selectedFilePath {
                VStack(alignment: .leading, spacing: 10) {
                    Text("已选择文件:")
                        .font(.headline)
                    
                    ScrollView(.horizontal, showsIndicators: true) {
                        Text(filePath)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(8)
                    .frame(maxHeight: 100)
                    
                    Button(action: {
                        config.clearFilePath()
                    }) {
                        Label("清除选择", systemImage: "xmark.circle.fill")
                            .foregroundColor(.red)
                    }
                    .buttonStyle(.plain)
                }
                .padding()
            } else {
                Text("未选择任何文件")
                    .foregroundColor(.secondary)
                    .padding()
            }
            
            Button(action: {
                #if os(macOS)
                FilePickerManager.selectAndSaveFile()
                #elseif os(iOS)
                showingFilePicker = true
                #endif
            }) {
                Label("选择文件", systemImage: "folder.fill")
                    .font(.headline)
                    .padding()
                    .frame(minWidth: 200)
                    .background(Color.accentColor)
                    .foregroundColor(.white)
                    .cornerRadius(10)
            }
            .buttonStyle(.plain)
            
            Divider()
                .padding(.vertical)
            
            // 文件夹选择部分
            Text("选择文件夹")
                .font(.title2)
                .fontWeight(.semibold)
            
            if let folderPath = config.selectedFolderPath {
                VStack(alignment: .leading, spacing: 10) {
                    Text("已选择文件夹:")
                        .font(.headline)
                    
                    ScrollView(.horizontal, showsIndicators: true) {
                        Text(folderPath)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .padding()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(8)
                    .frame(maxHeight: 100)
                    
                    Button(action: {
                        config.clearFolderPath()
                    }) {
                        Label("清除选择", systemImage: "xmark.circle.fill")
                            .foregroundColor(.red)
                    }
                    .buttonStyle(.plain)
                }
                .padding()
            } else {
                Text("未选择任何文件夹")
                    .foregroundColor(.secondary)
                    .padding()
            }
            
            Button(action: {
                #if os(macOS)
                FilePickerManager.selectAndSaveFolder()
                #elseif os(iOS)
                showingFolderPicker = true
                #endif
            }) {
                Label("选择文件夹", systemImage: "folder.badge.plus")
                    .font(.headline)
                    .padding()
                    .frame(minWidth: 200)
                    .background(Color.green)
                    .foregroundColor(.white)
                    .cornerRadius(10)
            }
            .buttonStyle(.plain)
            
            Spacer()
        }
        .padding()
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 500)
        #endif
        #if os(iOS)
        .sheet(isPresented: $showingFilePicker) {
            DocumentPicker(isPresented: $showingFilePicker, onDocumentPicked: { url in
                // DocumentPicker已经处理了文件复制和权限，直接使用路径
                Config.shared.selectedFilePath = url.path
            }, selectFolders: false)
        }
        .sheet(isPresented: $showingFolderPicker) {
            FolderPicker(isPresented: $showingFolderPicker) { url in
                // FolderPicker已经处理了权限，直接使用路径
                Config.shared.selectedFolderPath = url.path
            }
        }
        #endif
    }
}

#Preview {
    ContentView()
}
