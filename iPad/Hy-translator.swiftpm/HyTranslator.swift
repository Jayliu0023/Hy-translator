import SwiftUI
import PDFKit
import UniformTypeIdentifiers

@main
struct HyTranslator: App {
    @StateObject private var reader = Reader()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            ReaderScreen(reader:reader)
                .tint(Color.hy)
                .onChange(of:phase) { _,new in
                    if new != .active { reader.flush() }
                    if new == .background { reader.voice.stop() }
                }
                #if IPAD_CHECK
                .task { await DeviceChecks.run() }
                #endif
        }
    }
}

struct ReaderScreen: View {
    @ObservedObject var reader: Reader
    @State private var sidebar = true
    @State private var compactSidebar = false
    @State private var tab = SectionTab.outline
    @State private var picker = false
    @State private var manual = false
    @State private var help = false
    @FocusState private var searchFocus: Bool

    var body: some View {
        GeometryReader { frame in
            let narrow = frame.size.width < 900
            VStack(spacing:0) {
                toolbar(narrow:narrow,small:frame.size.width<570)
                Divider()
                if reader.searching { searchBar; Divider() }
                if let book=reader.book {
                    HStack(spacing:0) {
                        if sidebar && !narrow {
                            Sidebar(reader:reader,tab:$tab,hide:{}).frame(width:min(285,frame.size.width*0.26))
                            Divider()
                        }
                        ZStack(alignment:reader.cardAtTop ? .top : .bottom) {
                            if let pdf=reader.document {
                                PDFPages(reader:reader,document:pdf).id(book.id)
                                if reader.drawing { BoxGesture(reader:reader) }
                            } else {
                                TextPages(reader:reader).id(book.id)
                            }
                            if let passage=reader.selected {
                                TranslationCard(reader:reader,passage:passage)
                                    .frame(maxWidth:520).padding(12)
                            }
                        }.frame(maxWidth:.infinity,maxHeight:.infinity)
                    }
                } else { welcome }
            }
            .background(Color(uiColor:.systemBackground))
            .overlay { if reader.importing {ProgressView("正在导入…").padding(24).background(.regularMaterial,in:RoundedRectangle(cornerRadius:16))} }
            .overlay(alignment:.leading) {
                if compactSidebar && narrow && reader.book != nil {
                    ZStack(alignment:.leading) {
                        Color.black.opacity(0.22).onTapGesture {compactSidebar=false}
                        Sidebar(reader:reader,tab:$tab,hide:{compactSidebar=false})
                            .frame(width:min(320,frame.size.width*0.84))
                            .shadow(radius:14)
                    }
                }
            }
            .onChange(of:narrow) { _,_ in compactSidebar=false }
        }
        .background {
            if let request=reader.request {
                LocalTranslation(request:request,finish:reader.finish).id(request.id)
            }
        }
        .fileImporter(isPresented:$picker,allowedContentTypes:[.pdf,.plainText,UTType(filenameExtension:"md") ?? .text,UTType(filenameExtension:"markdown") ?? .text]) { result in
            switch result {
            case .success(let url):reader.load(url)
            case .failure(let error):reader.warning=error.localizedDescription
            }
        }
        .sheet(item:$reader.noteEditor) { note in NoteEditor(reader:reader,note:note) }
        .sheet(isPresented:$manual) {ManualTranslation()}
        .sheet(isPresented:$help) {DeviceGuide()}
        .alert("Hy-translator",isPresented:Binding(get:{reader.warning != nil},set:{if !$0 {reader.warning=nil}})) {
            Button("好"){reader.warning=nil}
        } message: {Text(reader.warning ?? "")}
    }

    private func toolbar(narrow:Bool,small:Bool) -> some View {
        HStack(spacing:1) {
            if reader.book != nil {
                Button {
                    if narrow {compactSidebar.toggle()} else {sidebar.toggle()}
                } label: { icon("sidebar.left") }.accessibilityLabel("目录、书签和笔记")
            }
            Menu {
                Button {picker=true} label:{Label("从“文件”导入",systemImage:"folder.badge.plus")}
                if !reader.books.isEmpty {
                    Section("最近阅读") {
                        ForEach(reader.books) { item in
                            Button {do {try reader.open(item)} catch {reader.warning=error.localizedDescription}} label:{
                                Label(item.name,systemImage:reader.book==item ? "checkmark":"doc")
                            }
                        }
                    }
                }
                Button("使用说明与设备自检"){help=true}
            } label: {
                HStack(spacing:6) {
                    Image(systemName:"books.vertical")
                    Text(reader.book?.name ?? "Hy-translator").font(.headline).lineLimit(1).truncationMode(.middle)
                    Image(systemName:"chevron.down").font(.caption)
                }.frame(minHeight:44).padding(.horizontal,6)
            }.accessibilityLabel("文献库与导入")
            Spacer(minLength:0)
            if let doc=reader.document,!small {
                Text("\(reader.page+1) / \(doc.pageCount)").font(.footnote.monospacedDigit()).foregroundStyle(.secondary).padding(.horizontal,8)
            }
            if reader.book != nil {
                Button {
                    if reader.searching {reader.closeSearch()}
                    else {reader.dismiss();reader.searching=true;searchFocus=true}
                } label:{icon("magnifyingglass")}.keyboardShortcut("f",modifiers:.command).accessibilityLabel("搜索")
                if reader.hasPDF {
                    Button {reader.dismiss();reader.drawing.toggle()} label:{icon("rectangle.dashed").background(reader.drawing ? Color.hy.opacity(0.18):.clear,in:RoundedRectangle(cornerRadius:10))}.accessibilityLabel("框选笔记")
                }
            }
            Button {reader.dismiss();manual=true} label:{icon("character.bubble")}.accessibilityLabel("手动翻译")
            if !small {
                Button {picker=true} label:{icon("folder.badge.plus")}.keyboardShortcut("o",modifiers:.command).accessibilityLabel("导入文献")
            }
        }.padding(.horizontal,8).padding(.vertical,4)
    }

    private func icon(_ name:String)->some View {
        Image(systemName:name).font(.system(size:18,weight:.medium)).frame(width:44,height:44).contentShape(Rectangle())
    }
    private var searchBar: some View {
        HStack(spacing:4) {
            TextField("查找文档中的文字",text:$reader.query)
                .autocorrectionDisabled().textInputAutocapitalization(.never).textFieldStyle(.roundedBorder)
                .focused($searchFocus).onSubmit{reader.step(1)}.onChange(of:reader.query){_,_ in reader.find()}
            if reader.finding {ProgressView()}
            else if !reader.query.isEmpty {Text(reader.count==0 ? "无结果":"\(reader.match)/\(reader.count)").font(.caption.monospacedDigit())}
            Button {reader.step(-1)} label:{icon("chevron.up")}.disabled(reader.count==0).accessibilityLabel("上一项")
            Button {reader.step(1)} label:{icon("chevron.down")}.disabled(reader.count==0).accessibilityLabel("下一项")
            Button("完成"){reader.closeSearch()}.frame(minHeight:44)
        }.padding(.horizontal,12)
    }
    private var welcome: some View {
        VStack(spacing:20) {
            Spacer()
            Image(systemName:"book.pages").font(.system(size:54,weight:.light)).foregroundStyle(Color.hy)
            Text("Hy-translator").font(.largeTitle.bold())
            Text("长按选择英文，查看中文译文或听美式发音。").foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button {picker=true} label:{Label("打开 PDF 或 Markdown",systemImage:"folder").padding(.horizontal,12).padding(.vertical,6)}
                .buttonStyle(.borderedProminent).controlSize(.large)
            Button("试读两页示例") {
                do { reader.load(try Example.create(in:FileManager.default.temporaryDirectory)) }
                catch {reader.warning=error.localizedDescription}
            }.frame(minHeight:44)
            Spacer()
            Button("使用说明与设备自检"){help=true}.padding(.bottom,20)
        }.padding().frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}
