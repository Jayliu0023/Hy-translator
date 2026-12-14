import SwiftUI
import PDFKit
import AVFoundation

@MainActor enum DeviceChecks {
    static func run() async {
        func check(_ condition: Bool, _ message: String) {
            print(condition ? "PASS" : "FAIL",message);fflush(stdout)
            if !condition {exit(1)}
        }
        func settle(_ time:UInt64=500_000_000) async {try? await Task.sleep(nanoseconds:time)}
        func waitFor(_ description:String, _ ready: () -> Bool) async {
            for _ in 0..<200 {
                if ready() {return}
                await settle(100_000_000)
            }
            print("TIMEOUT", description)
        }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            try FileManager.default.createDirectory(at:tmp,withIntermediateDirectories:true)
            defer {try? FileManager.default.removeItem(at:tmp)}
            let shelf=Shelf(base:tmp.appendingPathComponent("Library"))
            let r=Reader(shelf:shelf)
            let sample=try Example.create(in:tmp)
            let file=try shelf.importFile(sample)
            try r.open(file)
            check(r.document?.pageCount==2 && r.chapters.map(\.title)==["Reading on iPad","Finding a passage"],"PDF text and embedded table of contents")
            let duplicate=try shelf.importFile(sample)
            check(file==duplicate,"duplicate import identifies the same book")
            let host=UIHostingController(rootView:ReaderScreen(reader:r))
            guard let scene=UIApplication.shared.connectedScenes.compactMap({$0 as? UIWindowScene}).first else {throw ReaderError.format}
            let window = UIWindow(windowScene:scene)
            window.rootViewController=host;window.makeKeyAndVisible()
            await waitFor("visible document") { (r.pdf?.bounds.width ?? 0) > 240 && (r.pdf?.bounds.height ?? 0) > 150 }
            guard let pdf=r.pdf,let doc=pdf.document,let selection=doc.findString(Example.sentence,withOptions:[]).first else {throw ReaderError.format}
            check(pdf.bounds.width>240 && pdf.bounds.height>150,"reader mounts a visible PDFKit view")
            pdf.setCurrentSelection(selection,animate:false)
            await waitFor("PDF selection") { r.selected?.text==Example.sentence }
            check(r.selected?.text==Example.sentence,"PDFKit selection reaches the translation card")
            func render(_ size: CGSize, _ label:String) async throws {
                let preview = UIHostingController(rootView:ReaderScreen(reader:r).tint(Color.hy).frame(width:size.width,height:size.height))
                preview.safeAreaRegions = []
                host.addChild(preview)
                preview.view.frame = CGRect(origin:.zero,size:size)
                host.view.addSubview(preview.view)
                preview.didMove(toParent:host)
                await settle()
                if let first=r.chapters.first {r.jump(first.anchor)}
                await settle()
                await waitFor("visible page") { r.pdf?.currentPage === r.document?.page(at:0) }
                let actualPage = r.pdf?.currentPage.flatMap { r.document?.index(for:$0) }
                print("Rendered",size,"page",actualPage as Any,"label",r.page,"PDF bounds",r.pdf?.bounds as Any)
                check((r.pdf?.bounds.width ?? 0) > 400 && actualPage==0,"PDF navigation at \(Int(size.width)) × \(Int(size.height))")
                let format=UIGraphicsImageRendererFormat();format.scale=1
                let data=UIGraphicsImageRenderer(size:size,format:format).pngData { _ in
                    preview.view.drawHierarchy(in:preview.view.bounds,afterScreenUpdates:true)
                }
                try data.write(to:URL(fileURLWithPath:ProcessInfo.processInfo.environment["HY_CHECK_OUT"] ?? tmp.path).appendingPathComponent(label+".png"))
                preview.willMove(toParent:nil);preview.view.removeFromSuperview();preview.removeFromParent()
            }
            guard let passage=r.selected else {throw ReaderError.format}
            check(!passage.anchors.isEmpty && passage.anchors[0].rects.count==1,"selection has a page and line coordinates")
            r.save(Mark(kind:.underline,passage:passage))
            r.save(Mark(kind:.note,passage:passage,content:"核对第 1 页"))
            r.save(Mark(kind:.vocabulary,passage:passage,content:"example"))
            check(doc.page(at:0)!.annotations.count==2,"underlines and notes attach without duplicating mark layers")
            let box=Passage(text:"图表",anchors:[Anchor(page:1,rects:[CGRect(x:100,y:240,width:170,height:90)])],region:true)
            r.save(Mark(kind:.note,passage:box,content:"图 1"))
            check(doc.page(at:1)!.annotations.first?.border?.style == .dashed,"region note has a dashed PDF border")
            r.dismiss();r.jump(r.chapters[1].anchor);await waitFor("chapter jump"){pdf.currentPage===doc.page(at:1)}
            check(pdf.currentPage===doc.page(at:1),"outline navigation reaches page two")
            r.bookmark();r.bookmark()
            check(r.state.marks.filter{$0.kind == .bookmark}.count==1,"bookmarks are unique per page")
            r.searching=true;r.query="WATER";r.find()
            await waitFor("PDF query") { !r.finding && r.count==2 && r.match==1 }
            print("PDF search count", r.count, "match", r.match, "active", r.finding)
            check(r.count==2 && r.match==1,"case-insensitive search across pages")
            r.step(-1);check(r.match==2 && pdf.highlightedSelections?.count==1,"find previous wraps and highlights result")
            r.query="missing987";r.find()
            await waitFor("no matches") { !r.finding && r.count==0 }
            check(r.count==0 && !r.finding,"no results clears search")
            r.closeSearch()
            r.jump(r.chapters[1].anchor);await settle();r.flush()
            let restored=Reader(shelf:shelf)
            check(restored.state.marks.count==5 && restored.state.location.page==1,"fresh local library restores notes, vocabulary, marks and position")
            check(restored.state.marks.contains(where:{$0.content=="核对第 1 页"}),"Unicode note text round-trips")
            check(PDFDocument(url:sample)?.page(at:0)?.annotations.isEmpty==true,"original document untouched")
            check(ReadingText.english("中文 RNA 来自 test.")=="RNA test." && ReadingText.english("纯中文。").isEmpty,"speech skips Chinese")
            check(AVSpeechSynthesisVoice(language:"en-US") != nil,"US English voice is available on test host")
            let md=tmp.appendingPathComponent("Example.md")
            try "# Chapter\n\nA **test** sentence.\n\n## Next\n\nMore TEST text.".write(to:md,atomically:true,encoding:.utf8)
            try r.open(shelf.importFile(md));await waitFor("Markdown view") { r.textView != nil }
            check(r.state.marks.isEmpty && r.chapters.map(\.depth)==[0,1],"Markdown headings and independent notes")
            guard let textView=r.textView else {throw ReaderError.format}
            textView.selectedRange=(textView.text as NSString).range(of:"test")
            await waitFor("Markdown selection") { r.selected?.text=="test" }
            check(r.selected?.text=="test","Markdown selection reaches reader")
            r.searching=true;r.query="test";r.find()
            await waitFor("Markdown query") { !r.finding && r.count==2 }
            check(r.count==2,"Markdown text search")
            r.translate("First");let old=r.request!.id;r.translate("Second")
            r.finish(old,"stale",nil)
            check(r.translation.isEmpty && r.request?.text=="Second","stale translation callback discarded")
            try r.open(file);await waitFor("restored PDF") { r.pdf != nil }
            check(r.book==file && r.state.marks.count==5 && r.request==nil,"changing books restores saved data without stale translation")
            r.dismiss()
            if let first=r.chapters.first {r.jump(first.anchor)}
            // Fixture for layout checks only. Catalyst does not provide TranslationSession.
            r.selected=passage;r.translation="水在零摄氏度结冰。"
            try await render(CGSize(width:1180,height:820),"landscape")
            try await render(CGSize(width:820,height:1180),"portrait")
            r.translation = String(repeating:"长选区排版检查。阅读时可以滚动查看翻译内容。",count:30)
            try await render(CGSize(width:820,height:1180),"long")
            print("IPAD COMPATIBILITY CHECKS COMPLETE");fflush(stdout)
            if !CommandLine.arguments.contains("--preview") {exit(0)}
        } catch {print("FAIL",error);fflush(stdout);exit(1)}
    }
}
