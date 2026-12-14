import SwiftUI

enum SectionTab: String, CaseIterable {
    case outline = "目录", bookmarks = "书签", notes = "笔记", vocabulary = "词汇"
    var kind: Mark.Kind? {
        switch self {
        case .outline:return nil
        case .bookmarks:return .bookmark
        case .notes:return .note
        case .vocabulary:return .vocabulary
        }
    }
}

struct Sidebar: View {
    @ObservedObject var reader: Reader
    @Binding var tab: SectionTab
    let hide: () -> Void
    @State private var delete: Mark?
    var body: some View {
        VStack(spacing:0) {
            Picker("侧栏",selection:$tab) {
                ForEach(SectionTab.allCases,id:\.self) { item in Text(item.rawValue).tag(item) }
            }.pickerStyle(.segmented).padding(12)
            if tab == .outline {
                if reader.chapters.isEmpty {
                    hint(reader.hasPDF ? "这份 PDF 没有内置目录" : "这份文档没有章节标题")
                } else {
                    ScrollView {
                        LazyVStack(alignment:.leading,spacing:3) {
                            ForEach(reader.chapters) { item in
                                Button {
                                    reader.dismiss();reader.jump(item.anchor);hide()
                                } label: {
                                    HStack(alignment:.firstTextBaseline,spacing:6) {
                                        Text(item.title).lineLimit(3).multilineTextAlignment(.leading)
                                            .font(.subheadline.weight(item.depth == 0 ? .semibold : .regular))
                                            .foregroundStyle(.primary)
                                        Spacer(minLength:2)
                                        if reader.hasPDF {Text("\(item.anchor.page+1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)}
                                    }.padding(.leading,CGFloat(min(item.depth,4)*10)).padding(10)
                                        .frame(maxWidth:.infinity,minHeight:44,alignment:.leading)
                                        .background(reader.hasPDF && reader.page == item.anchor.page ? Color.hy.opacity(0.10) : Color.clear,in:RoundedRectangle(cornerRadius:9))
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain)
                            }
                        }.padding(.horizontal,9)
                    }
                }
            } else {
                if tab == .bookmarks {
                    Button {reader.bookmark()} label: {Label("添加当前位置",systemImage:"bookmark.badge.plus").frame(maxWidth:.infinity,minHeight:44)}
                }
                let marks = reader.state.marks.filter { $0.kind == tab.kind }.sorted {
                    let a = $0.passage.anchors.first ?? Anchor(page:0), b = $1.passage.anchors.first ?? Anchor(page:0)
                    if a.page != b.page {return a.page < b.page}
                    if reader.hasPDF { return (a.rects.first?.maxY ?? 0) > (b.rects.first?.maxY ?? 0) }
                    return a.offset < b.offset
                }
                if marks.isEmpty {
                    hint(tab == .notes ? "选中文字后点“笔记”，或框选 PDF 区域。" : tab == .vocabulary ? "选中英文并点星标，保存在这篇文献中。" : "还没有手动书签")
                } else {
                    List(marks) { item in
                        VStack(alignment:.leading,spacing:6) {
                            Button {
                                reader.dismiss()
                                if let a = item.passage.anchors.first { reader.jump(a) }
                                if item.kind == .vocabulary {reader.present(item.passage)}
                                hide()
                            } label: {
                                VStack(alignment:.leading,spacing:4) {
                                    if reader.hasPDF && tab != .bookmarks {Text("第 \(item.passage.page+1) 页").font(.caption).foregroundStyle(.secondary)}
                                    Text(item.passage.text).font(.subheadline.weight(.medium)).lineLimit(3).multilineTextAlignment(.leading)
                                    if !item.content.isEmpty { Text(item.content).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
                                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            if item.kind == .note {
                                Button("编辑笔记"){reader.noteEditor=item}.buttonStyle(.borderless).font(.footnote)
                            }
                        }.swipeActions {Button("删除",role:.destructive){delete=item}}
                    }.listStyle(.plain).scrollContentBackground(.hidden)
                }
            }
        }.background(Color(uiColor:.secondarySystemBackground))
            .confirmationDialog("删除这条记录？",isPresented:Binding(get:{delete != nil},set:{if !$0 {delete=nil}}),titleVisibility:.visible,presenting:delete) { item in
                Button("删除",role:.destructive){reader.remove(item)}
                Button("取消",role:.cancel){}
            }
    }
    func hint(_ message:String) -> some View {
        Text(message).font(.subheadline).foregroundStyle(.secondary).padding(20)
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
    }
}

struct NoteEditor: View {
    @ObservedObject var reader: Reader
    @State var note: Mark
    @Environment(\.dismiss) var close
    @FocusState private var editing: Bool
    var body: some View {
        NavigationStack {
            VStack(alignment:.leading) {
                Text(note.passage.text).font(.callout).foregroundStyle(.secondary).lineLimit(5)
                Divider()
                TextEditor(text:$note.content).focused($editing)
            }.padding().navigationTitle("笔记").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction){Button("取消"){close()}}
                    ToolbarItem(placement:.confirmationAction){Button("保存"){reader.save(note);reader.dismiss();close()}.disabled(note.content.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}
                }
        }.onAppear { editing = true }.interactiveDismissDisabled(!note.content.isEmpty)
    }
}
