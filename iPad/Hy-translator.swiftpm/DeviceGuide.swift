import SwiftUI
import AVFoundation
import PDFKit

struct DeviceGuide: View {
    @Environment(\.dismiss) var dismiss
    @State private var request: TranslationRequest?
    @State private var response = ""
    @State private var failure: String?
    @State private var pdf = ""
    @StateObject private var voice = Voice()
    var body: some View {
        NavigationStack {
            List {
                Section("在这台设备上检查") {
                    Text("PDF 文字与目录  ·  " + pdf)
                    Text(AVSpeechSynthesisVoice(language:"en-US") == nil ? "未找到美式英语语音" : "已找到美式英语语音")
                    HStack {
                        Text(Example.sentence)
                        Spacer()
                        SpeakButton(voice:voice,text:Example.sentence)
                    }
                    Button("测试本机英译简中") {
                        failure=nil;response=""
                        request=TranslationRequest(text:Example.sentence)
                    }.disabled(request != nil)
                    if request != nil {ProgressView("等待系统翻译…")}
                    if !response.isEmpty {Text(response).foregroundStyle(Color.hy)}
                    if let failure {Text(failure).foregroundStyle(.secondary)}
                    Text("首次使用请允许系统下载语言包。下载后可开启飞行模式再试，译文应表达“水在零摄氏度结冰”。").font(.footnote).foregroundStyle(.secondary)
                }
                Section("阅读") {
                    Text("从“文件”导入 PDF、Markdown 或 TXT。点文档名切换文献。请保留这一份 App 项目，以便下次访问本地数据。")
                    Text("长按选中文字，拖动两端调整范围。翻译卡上的扬声器朗读英文原文。高亮、下划线和星标可再次点按取消。")
                    Text("点左上角侧栏按钮查看目录、书签、笔记和词汇。PDF 的章节来自内置目录。横屏可让目录常驻。")
                    Text("点虚线矩形后拖动，在 PDF 图表上添加笔记。扫描页可框选记录，划词翻译需有文字层。")
                }
            }.navigationTitle("使用说明与设备自检").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.confirmationAction){ Button("完成"){dismiss()} } }
                .onAppear {
                    do {
                        let url=try Example.create(in:FileManager.default.temporaryDirectory)
                        let doc=PDFDocument(url:url)
                        let hits=doc?.findString("water",withOptions:.caseInsensitive)
                        pdf=(doc?.pageCount==2 && doc?.outlineRoot?.numberOfChildren==2 && hits?.count==2) ? "通过" : "未通过"
                    } catch {pdf=error.localizedDescription}
                }
                .background {
                    if let request {
                        LocalTranslation(request:request) { id,answer,error in
                            guard self.request?.id==id else{return}
                            self.response=answer ?? "";self.failure=error;self.request=nil
                        }.id(request.id)
                    }
                }
        }.onDisappear {voice.stop()}
    }
}
