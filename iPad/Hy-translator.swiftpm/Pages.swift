import SwiftUI
import PDFKit
import UIKit

struct PDFPages: UIViewRepresentable {
    let reader: Reader
    let document: PDFDocument
    func makeCoordinator() -> Coordinator { Coordinator(reader) }
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.displaysPageBreaks = true
        view.backgroundColor = .secondarySystemBackground
        view.document = document
        view.autoScales = true
        reader.pdf = view
        let coordinator = context.coordinator
        let center = NotificationCenter.default
        center.addObserver(coordinator,selector:#selector(Coordinator.selection(_:)),name:.PDFViewSelectionChanged,object:view)
        center.addObserver(coordinator,selector:#selector(Coordinator.page(_:)),name:.PDFViewPageChanged,object:view)
        let tap = UITapGestureRecognizer(target:coordinator,action:#selector(Coordinator.mark(_:)))
        tap.cancelsTouchesInView = false; tap.delegate = coordinator; view.addGestureRecognizer(tap)
        let initial = reader.state.location
        DispatchQueue.main.async {
            guard reader.pdf === view else {return}
            view.layoutIfNeeded();view.autoScales = true
            reader.decorate();reader.jump(initial)
            if let page = view.currentPage { reader.page = document.index(for:page) }
        }
        return view
    }
    func updateUIView(_ uiView: PDFView, context: Context) {}
    @MainActor final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let reader: Reader
        init(_ reader: Reader) { self.reader = reader }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
        @objc func mark(_ tap: UITapGestureRecognizer) {
            guard let pdf = reader.pdf, tap.view === pdf else {return}
            let pt = tap.location(in:pdf)
            guard let page = pdf.page(for:pt, nearest:false) else {return}
            let point = pdf.convert(pt,to:page)
            if let a = page.annotations.reversed().first(where: { $0.bounds.insetBy(dx:-2,dy:-2).contains(point) }) { reader.tapped(a) }
        }
        @objc func page(_ notification: Notification) {
            guard let view = notification.object as? PDFView,view === reader.pdf,
                  view.currentPage != nil, let doc = view.document else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.reader.pdf === view,let current = view.currentPage else {return}
                let index = doc.index(for:current)
                guard index < doc.pageCount else {return}
                self.reader.page = index;self.reader.saveSoon()
            }
        }
        @objc func selection(_ notification: Notification) {
            guard let view = notification.object as? PDFView,view === reader.pdf,let doc = view.document else {return}
            guard let selection = view.currentSelection, let raw = selection.string, !raw.isEmpty else {
                reader.select(nil); return
            }
            let lines = selection.selectionsByLine()
            let anchors = selection.pages.compactMap { p -> Anchor? in
                let rects = lines.filter { $0.pages.contains(p) }.map { $0.bounds(for:p) }.filter { !$0.isNull && !$0.isEmpty }
                return rects.isEmpty ? nil : Anchor(page:doc.index(for:p),rects:rects)
            }
            if !anchors.isEmpty { reader.select(Passage(text:ReadingText.clean(raw),anchors:anchors)) }
        }
    }
}

struct TextPages: UIViewRepresentable {
    let reader: Reader
    func makeCoordinator() -> Coordinator { Coordinator(reader) }
    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false;view.isSelectable = true
        view.textContainerInset = UIEdgeInsets(top:28,left:26,bottom:100,right:26)
        view.delegate = context.coordinator
        let tap = UITapGestureRecognizer(target:context.coordinator,action:#selector(Coordinator.mark(_:)))
        tap.cancelsTouchesInView = false;tap.delegate=context.coordinator
        view.addGestureRecognizer(tap)
        reader.textView = view
        let initial = reader.state.location
        reader.decorate()
        DispatchQueue.main.async {
            guard reader.textView === view else{return}
            view.layoutIfNeeded();reader.jump(initial)
        }
        return view
    }
    func updateUIView(_ uiView: UITextView, context: Context) {}
    @MainActor final class Coordinator:NSObject,UITextViewDelegate,UIGestureRecognizerDelegate {
        let reader: Reader
        init(_ reader: Reader) { self.reader = reader }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
        @objc func mark(_ tap: UITapGestureRecognizer) {
            guard let tv=reader.textView,tap.view === tv,
                  let range=tv.characterRange(at:tap.location(in:tv)) else {return}
            let offset=tv.offset(from:tv.beginningOfDocument,to:range.start)
            if let item=reader.state.marks.last(where: {
                guard [.note,.highlight,.underline].contains($0.kind),let a=$0.passage.anchors.first else{return false}
                return offset>=a.offset && offset<a.offset+a.length
            }) { reader.present(item.passage) }
        }
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if scrollView === reader.textView {reader.saveSoon()}
        }
        func textViewDidChangeSelection(_ textView: UITextView) {
            guard reader.textView === textView else{return}
            let r = textView.selectedRange
            guard r.location != NSNotFound,r.length > 0,NSMaxRange(r) <= reader.prose.length else {reader.select(nil);return}
            reader.select(Passage(text:ReadingText.clean((reader.prose.string as NSString).substring(with:r)),
                                  anchors:[Anchor(page:0,offset:r.location,length:r.length)]))
        }
    }
}

struct BoxGesture: View {
    @ObservedObject var reader: Reader
    @State private var rect = CGRect.zero
    var body: some View {
        ZStack(alignment:.topLeading) {
            Color.gray.opacity(0.05).contentShape(Rectangle())
            Rectangle().stroke(Color.teal,style:StrokeStyle(lineWidth:2,dash:[7,4]))
                .frame(width:rect.width,height:rect.height).offset(x:rect.minX,y:rect.minY)
            Text("拖动框选，松手写 Note").font(.footnote.bold()).padding(10)
                .background(.regularMaterial,in:Capsule()).padding(10).allowsHitTesting(false)
        }.gesture(DragGesture(minimumDistance:3).onChanged { drag in
            rect = CGRect(x:drag.startLocation.x,y:drag.startLocation.y,width:drag.translation.width,height:drag.translation.height).standardized
        }.onEnded { drag in
            defer { rect = .zero;reader.drawing = false }
            guard let pdf = reader.pdf,let doc = pdf.document else{return}
            let start = CGPoint(x:drag.startLocation.x+pdf.bounds.minX,y:drag.startLocation.y+pdf.bounds.minY)
            guard let p = pdf.page(for:start,nearest:false) else{return}
            let region = pdf.convert(rect.offsetBy(dx:pdf.bounds.minX,dy:pdf.bounds.minY),to:p).intersection(p.bounds(for:pdf.displayBox))
            guard !region.isNull,region.width > 3,region.height > 3 else{return}
            let i = doc.index(for:p)
            let passage = Passage(text:"第 \(i+1) 页 · 框选区域",anchors:[Anchor(page:i,rects:[region])],region:true)
            reader.noteEditor = Mark(kind:.note,passage:passage)
        })
    }
}
