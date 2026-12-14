import SwiftUI
import UIKit

extension Color {
    static let hy = Color(red:0.04,green:0.44,blue:0.34)
}

struct SpeakButton: View {
    @ObservedObject var voice: Voice
    let text: String
    var body: some View {
        Button {voice.toggle(text)} label: {
            Image(systemName:voice.playing ? "stop.fill":"speaker.wave.2.fill")
                .frame(width:44,height:44)
        }.disabled(ReadingText.english(text).isEmpty).accessibilityLabel(voice.playing ? "停止朗读":"美音朗读")
    }
}

struct TranslationCard: View {
    @ObservedObject var reader: Reader
    let passage: Passage
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack(spacing:4) {
                Image(systemName:"character.book.closed.fill").foregroundStyle(Color.hy)
                Text(passage.region ? "框选笔记" : "划词翻译").font(.headline)
                Spacer()
                if !passage.region {SpeakButton(voice:reader.voice,text:passage.text)}
                Button {reader.dismiss()} label: { Image(systemName:"xmark").frame(width:42,height:44) }.accessibilityLabel("收起")
            }
            Text(passage.text).lineLimit(2).font(.subheadline).foregroundStyle(.secondary)
            if !passage.region {
                if reader.request != nil {ProgressView("正在本机翻译…").controlSize(.small).padding(.vertical,5)}
                else if let error = reader.translationError {
                    ScrollView {Text(error).font(.footnote).frame(maxWidth:.infinity,alignment:.leading)}.frame(maxHeight:66)
                    Button("重新翻译"){reader.translate(passage.text)}
                } else if !reader.translation.isEmpty {
                    let result = Text(reader.translation).lineSpacing(4).textSelection(.enabled)
                        .frame(maxWidth:.infinity,alignment:.leading)
                    if reader.translation.count <= 48 {
                        result.fixedSize(horizontal:false,vertical:true)
                    } else {
                        ScrollView {result}.frame(height:124)
                    }
                }
            }
            Divider()
            HStack(spacing:0) {
                if !passage.region {
                    markButton(.highlight,"highlighter","高亮")
                    markButton(.underline,"underline","下划线")
                    if !ReadingText.english(passage.text).isEmpty {markButton(.vocabulary,"star","收藏词汇")}
                }
                Button {
                    reader.noteEditor=reader.state.marks.first { $0.passage==passage && $0.kind == .note } ?? Mark(kind:.note,passage:passage)
                } label: {Label("笔记",systemImage:"square.and.pencil").frame(minWidth:68,minHeight:44)}
                Spacer(minLength:0)
                if !passage.region {
                    Button {UIPasteboard.general.string=reader.translation.isEmpty ? passage.text : reader.translation} label: {
                        Image(systemName:"doc.on.doc").frame(width:44,height:44)
                    }.accessibilityLabel(reader.translation.isEmpty ? "复制原文":"复制译文")
                }
            }.font(.body)
        }.padding(.horizontal,15).padding(.vertical,6)
            .background(.regularMaterial,in:RoundedRectangle(cornerRadius:18))
            .overlay(RoundedRectangle(cornerRadius:18).stroke(.gray.opacity(0.24)))
            .shadow(color:.black.opacity(0.14),radius:12,y:4)
    }
    private func markButton(_ kind:Mark.Kind,_ icon:String,_ title:String) -> some View {
        let existing=reader.state.marks.first { $0.kind==kind && $0.passage==passage }
        return Button {
            if let existing {reader.remove(existing)}
            else {reader.save(Mark(kind:kind,passage:passage,content:kind == .vocabulary ? reader.translation:""))}
        } label: {
            Image(systemName:icon).frame(width:42,height:42)
                .background(existing == nil ? Color.clear : Color.hy.opacity(0.14),in:RoundedRectangle(cornerRadius:9))
        }.accessibilityLabel(existing == nil ? title:"取消"+title)
    }
}

struct ManualTranslation: View {
    @Environment(\.dismiss) var dismiss
    @StateObject private var voice = Voice()
    @State private var text = ""
    @State private var request: TranslationRequest?
    @State private var answer = ""
    @State private var error: String?
    var body: some View {
        NavigationStack {
            VStack(alignment:.leading,spacing:12) {
                HStack {
                    Text("英语").font(.headline)
                    Spacer()
                    SpeakButton(voice:voice,text:text)
                    Button("翻译") {request=TranslationRequest(text:ReadingText.clean(text));answer="";error=nil}
                        .buttonStyle(.borderedProminent).disabled(ReadingText.english(text).isEmpty || request != nil)
                }
                TextEditor(text:$text).font(.body).onChange(of:text){ _,_ in request=nil;voice.stop();answer="";error=nil }
                Divider()
                HStack {
                    Text("简体中文").font(.headline)
                    Spacer()
                    if request != nil { ProgressView() }
                    Button("复制"){UIPasteboard.general.string=answer}.disabled(answer.isEmpty)
                }
                ScrollView { Text(error ?? answer).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }
                    .frame(maxHeight:.infinity)
            }.padding(20).navigationTitle("本机翻译").navigationBarTitleDisplayMode(.inline)
                .toolbar {ToolbarItem(placement:.confirmationAction){Button("完成"){dismiss()}}}
                .background {
                    if let request {
                        LocalTranslation(request:request) { id,result,message in
                            guard self.request?.id==id else{return}
                            answer=result ?? "";error=message;self.request=nil
                        }.id(request.id)
                    }
                }
        }.onDisappear {voice.stop()}
    }
}
