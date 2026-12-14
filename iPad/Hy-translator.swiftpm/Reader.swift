import SwiftUI
import UIKit
import PDFKit
import AVFoundation

@MainActor
final class Voice: NSObject, AVSpeechSynthesizerDelegate, ObservableObject {
    @Published private(set) var playing = false
    private let synth = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?
    override init() { super.init(); synth.delegate = self }
    func stop() {
        current = nil
        synth.stopSpeaking(at: .immediate)
        playing = false
    }
    func toggle(_ text: String) {
        if playing { stop(); return }
        let english = ReadingText.english(text)
        guard !english.isEmpty else { return }
        let item = AVSpeechUtterance(string: english)
        item.voice = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "en-US" && $0.quality.rawValue >= AVSpeechSynthesisVoiceQuality.enhanced.rawValue }
            .max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "en-US")
        guard item.voice != nil else { return }
        item.rate = 0.46
        current = item
        playing = true
        synth.speak(item)
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let completed = ObjectIdentifier(utterance)
        Task { @MainActor in
            if let current = self.current, ObjectIdentifier(current) == completed {
                self.current = nil
                self.playing = false
            }
        }
    }
}

@MainActor
final class Reader: ObservableObject {
    let shelf: Shelf
    let voice = Voice()
    @Published private(set) var books = [Book]()
    @Published private(set) var book: Book?
    @Published private(set) var state = ReadingState()
    @Published var chapters = [Chapter]()
    @Published var page = 0
    @Published var selected: Passage?
    @Published var translation = ""
    @Published var request: TranslationRequest?
    @Published var translationError: String?
    @Published var warning: String?
    @Published var drawing = false
    @Published var searching = false
    @Published var query = ""
    @Published var match = 0
    @Published var count = 0
    @Published var finding = false
    @Published var noteEditor: Mark?
    @Published var importing = false
    private(set) var document: PDFDocument?
    private(set) var prose = NSAttributedString()
    weak var pdf: PDFView?
    weak var textView: UITextView?
    private var annotations = [(PDFAnnotation, Passage)]()
    private var selectionTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var hits = [Anchor]()
    @Published private(set) var cardAtTop = false
    var hasPDF: Bool { book?.isPDF == true }
    var location: Anchor {
        if let pdf, let doc = document, let p = pdf.currentPage, p.document === doc {
            let i = doc.index(for: p)
            let area = pdf.convert(pdf.bounds, to: p).intersection(p.bounds(for: pdf.displayBox))
            if !area.isNull, !area.isEmpty { return Anchor(page: i, rects: [area]) }
            return Anchor(page: i)
        }
        if let tv = textView, !hasPDF {
            let offset = tv.characterRange(at: CGPoint(x: tv.textContainerInset.left + 4, y: tv.contentOffset.y + tv.textContainerInset.top + 3))
                .map { tv.offset(from: tv.beginningOfDocument, to: $0.start) }
            return Anchor(page: 0, offset: offset ?? max(0, tv.layoutManager.characterIndex(for: CGPoint(x: 1, y: max(0,tv.contentOffset.y)), in: tv.textContainer, fractionOfDistanceBetweenInsertionPoints: nil)))
        }
        return state.location
    }

    init(shelf: Shelf = Shelf()) {
        self.shelf = shelf
        do {
            books = try shelf.read(shelf.shelfURL, fallback: [Book]())
            if let last = books.first { try open(last) }
        } catch { warning = error.localizedDescription }
    }

    func load(_ url: URL) {
        importing = true
        let storage = shelf
        Task {
            defer { importing = false }
            do {
                let file = try await Task.detached(priority: .userInitiated) { try storage.importFile(url) }.value
                try open(file)
            } catch { warning = error.localizedDescription }
        }
    }

    func open(_ file: Book) throws {
        if file.id == book?.id { return }
        let url = shelf.content(file)
        let next = try shelf.read(shelf.stateURL(file), fallback: ReadingState())
        var pdfDoc: PDFDocument?
        var rendered = NSAttributedString()
        var toc = [Chapter]()
        if file.isPDF {
            guard let doc = PDFDocument(url: url), doc.pageCount > 0 else { throw ReaderError.format }
            guard !doc.isLocked else { throw ReaderError.locked }
            pdfDoc = doc
            func walk(_ node: PDFOutline, depth: Int) {
                guard depth < 48 else { return }
                for i in 0..<node.numberOfChildren {
                    guard let child = node.child(at: i) else { continue }
                    if let d = child.destination, let p = d.page, p.document === doc {
                        let bounds = p.bounds(for: .cropBox)
                        let y = min(bounds.maxY, max(bounds.minY, d.point.y))
                        let rect = CGRect(x: bounds.minX, y: y - 1, width: 1, height: 1)
                        toc.append(Chapter(title: ReadingText.clean(child.label ?? "章节"), depth: depth, anchor: Anchor(page: doc.index(for:p),rects:[rect])))
                    }
                    walk(child, depth: depth+1)
                }
            }
            if let root = doc.outlineRoot { walk(root, depth: 0) }
        } else {
            (rendered, toc) = Self.markdown(try String(contentsOf: url, encoding: .utf8))
        }
        flush()
        closeSearch()
        dismiss()
        drawing = false
        pdf = nil; textView = nil; annotations = []
        document = pdfDoc; prose = rendered; chapters = toc
        state = next; page = next.location.page; book = file
        books = [file] + books.filter { $0.id != file.id }
        try shelf.save(books, to: shelf.shelfURL)
    }

    static func markdown(_ text: String) -> (NSAttributedString, [Chapter]) {
        let output = NSMutableAttributedString()
        var headings = [Chapter]()
        var code = false
        for raw in text.components(separatedBy: .newlines) {
            if raw.hasPrefix("```") { code.toggle(); continue }
            let n = raw.prefix(while: { $0 == "#" }).count
            let isHeading = !code && (1...6).contains(n) && raw.dropFirst(n).first == " "
            let line = isHeading ? String(raw.dropFirst(n + 1)) : raw
            let value = code ? line : (try? AttributedString(markdown: line, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))).map { String($0.characters) } ?? line
            if isHeading {
                headings.append(Chapter(title: value, depth: n-1, anchor: Anchor(page: 0, offset: output.length)))
            }
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 5
            style.paragraphSpacing = isHeading ? 10 : 4
            let font: UIFont = isHeading ? .systemFont(ofSize: CGFloat(max(18, 32 - n*3)), weight: .semibold)
                : (code ? .monospacedSystemFont(ofSize: 15, weight: .regular) : .systemFont(ofSize: 18))
            output.append(NSAttributedString(string: value + "\n", attributes: [.font: font, .foregroundColor: UIColor.label, .paragraphStyle: style]))
        }
        return (output, headings)
    }

    func saveSoon() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            if !Task.isCancelled { self?.flush() }
        }
    }

    func flush() {
        saveTask?.cancel()
        guard let book else { return }
        state.location = location
        do { try shelf.save(state, to: shelf.stateURL(book)) }
        catch { warning = "保存失败。" + error.localizedDescription }
    }

    func select(_ passage: Passage?) {
        selectionTask?.cancel()
        guard let passage, !passage.text.isEmpty else { return }
        selectionTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 380_000_000)
            guard !Task.isCancelled else { return }
            self?.present(passage)
        }
    }
    func present(_ passage: Passage) {
        selectionTask?.cancel();voice.stop()
        cardAtTop = false
        if let pdf, let doc = document {
            for a in passage.anchors where a.page >= 0 && a.page < doc.pageCount {
                guard let p = doc.page(at:a.page), pdf.visiblePages.contains(p) else {continue}
                let visible = a.rects.map{pdf.convert($0,from:p)}.filter{$0.intersects(pdf.bounds)}
                if let first=visible.first,let last=visible.last {
                    cardAtTop = (first.minY+last.maxY)/2 > pdf.bounds.midY
                    break
                }
            }
        } else if let tv=textView,let range=tv.selectedTextRange {
            cardAtTop = tv.firstRect(for:range).midY > tv.bounds.midY
        }
        selected = passage
        request = nil; translation = ""; translationError = nil
        if !passage.region { translate(passage.text) }
    }
    func translate(_ text: String) {
        request = nil; translation = ""; translationError = nil
        let original = ReadingText.clean(text)
        guard !ReadingText.english(original).isEmpty else { return }
        if original.count > 5000 { translationError = "选区超过 5,000 字符，请分段选择。"; return }
        request = TranslationRequest(text: original)
    }
    func finish(_ id: UUID, _ result: String?, _ error: String?) {
        guard request?.id == id else { return }
        translation = result ?? ""; translationError = error; request = nil
        if let result, let selected, let i = state.marks.firstIndex(where:{ $0.kind == .vocabulary && $0.passage == selected && $0.content.isEmpty }) {
            state.marks[i].content = result
            flush()
        }
    }
    func dismiss() {
        selectionTask?.cancel(); voice.stop()
        selected = nil; request = nil; translation = ""; translationError = nil
        pdf?.clearSelection()
        if let tv = textView { tv.selectedRange = NSRange(location: tv.selectedRange.location, length: 0) }
    }

    func jump(_ a: Anchor) {
        if let pdf, let doc = document, a.page >= 0, a.page < doc.pageCount, let p = doc.page(at: a.page) {
            let b = p.bounds(for: pdf.displayBox)
            let point = a.rects.first.map { CGPoint(x: $0.width > 1 ? $0.minX : b.minX, y: min($0.maxY + ($0.height > 100 ? 0 : 18), b.maxY)) } ?? CGPoint(x: b.minX, y: b.maxY)
            pdf.go(to: PDFDestination(page: p, at: point))
            if let current=pdf.currentPage { page=doc.index(for:current) }
        } else if let tv = textView, prose.length > 0 {
            let r = NSRange(location: max(0, min(a.offset, prose.length-1)), length: 1)
            tv.layoutManager.ensureLayout(forCharacterRange: r)
            let glyphs = tv.layoutManager.glyphRange(forCharacterRange: r, actualCharacterRange: nil)
            let y = tv.layoutManager.boundingRect(forGlyphRange:glyphs, in:tv.textContainer).minY
            tv.setContentOffset(CGPoint(x: 0, y: min(max(0,tv.contentSize.height-tv.bounds.height),max(0,y))), animated: false)
        }
    }

    func bookmark() {
        let a = location
        let title = hasPDF ? "第 \(a.page + 1) 页" : String((prose.string as NSString).substring(from:min(prose.length,a.offset)).prefix(54))
        let passage = Passage(text: ReadingText.clean(title), anchors: [a])
        if let i = state.marks.firstIndex(where: { $0.kind == .bookmark && (hasPDF ? $0.passage.page == a.page : $0.passage.anchors.first?.offset == a.offset) }) {
            state.marks.remove(at: i)
        }
        save(Mark(kind: .bookmark, passage: passage))
    }
    func save(_ mark: Mark) {
        state.marks.removeAll { $0.id == mark.id || ($0.kind == mark.kind && $0.passage == mark.passage && mark.kind != .note) }
        state.marks.append(mark); decorate();flush()
    }
    func remove(_ mark: Mark) {
        state.marks.removeAll { $0.id == mark.id }; decorate(); flush()
    }
    func tapped(_ annotation: PDFAnnotation) {
        if let passage = annotations.first(where: { $0.0 === annotation })?.1 { present(passage) }
    }
    func decorate() {
        if let doc = document {
            for (annotation, _) in annotations { annotation.page?.removeAnnotation(annotation) }
            annotations = []
            for mark in state.marks where [.note,.highlight,.underline].contains(mark.kind) {
                for a in mark.passage.anchors where a.page >= 0 && a.page < doc.pageCount {
                    guard let p = doc.page(at:a.page) else { continue }
                    for rect in a.rects where !rect.isEmpty && !rect.isNull {
                        let box = mark.passage.region
                        let item = PDFAnnotation(bounds: rect, forType: box ? .square : (mark.kind == .highlight ? .highlight : .underline), withProperties: nil)
                        item.color = box ? .systemGray : (mark.kind == .highlight ? UIColor.systemYellow.withAlphaComponent(0.45) : (mark.kind == .note ? .systemTeal : .systemBlue))
                        if box {
                            let border = PDFBorder();border.style = .dashed; border.dashPattern = [5, 3];border.lineWidth = 1.6;item.border = border
                        }
                        item.shouldPrint = false
                        p.addAnnotation(item);annotations.append((item,mark.passage))
                    }
                }
            }
            pdf?.setNeedsDisplay()
        } else if let tv = textView {
            let text = NSMutableAttributedString(attributedString:prose)
            for mark in state.marks where [.note,.highlight,.underline].contains(mark.kind) {
                guard let a = mark.passage.anchors.first, a.offset >= 0, a.offset+a.length <= text.length else { continue }
                let range = NSRange(location:a.offset,length:a.length)
                if mark.kind == .highlight { text.addAttribute(.backgroundColor, value: UIColor.systemYellow.withAlphaComponent(0.4), range: range) }
                else { text.addAttributes([.underlineStyle:NSUnderlineStyle.single.rawValue,.underlineColor:mark.kind == .note ? UIColor.systemTeal : UIColor.systemBlue], range: range) }
            }
            if match > 0, match <= hits.count {
                let a = hits[match-1]
                text.addAttribute(.backgroundColor, value: UIColor.systemOrange.withAlphaComponent(0.6), range: NSRange(location:a.offset,length:a.length))
            }
            let offset = tv.contentOffset
            tv.attributedText = text; tv.setContentOffset(offset, animated:false)
        }
    }

    func closeSearch() {
        searchTask?.cancel();searching = false;query = "";clearHits()
    }
    func clearHits() {
        hits = []; count = 0; match = 0; finding = false
        pdf?.highlightedSelections = nil
        if textView != nil { decorate() }
    }
    func find() {
        searchTask?.cancel();clearHits()
        let term = query.trimmingCharacters(in:.whitespacesAndNewlines)
        guard searching,!term.isEmpty else {return}
        finding = true
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 220_000_000)
            guard let self,!Task.isCancelled else{return}
            var results = [Anchor]()
            for i in 0..<(self.document?.pageCount ?? 1) {
                if Task.isCancelled {return}
                autoreleasepool {
                    let text = (self.document?.page(at:i)?.string ?? self.prose.string) as NSString
                    var start = 0
                    while start < text.length {
                        let r = text.range(of:term,options:.caseInsensitive,range:NSRange(location:start,length:text.length-start))
                        if r.location == NSNotFound || r.length == 0 {break}
                        results.append(Anchor(page:i,offset:r.location,length:r.length))
                        start = NSMaxRange(r)
                    }
                }
                await Task.yield()
            }
            guard !Task.isCancelled else{return}
            self.hits = results;self.count = results.count;self.finding = false
            if !results.isEmpty {self.step(1)}
        }
    }
    func step(_ increment:Int) {
        guard count>0 else{return}
        match = (match-1+increment+count)%count+1
        let a = hits[match-1]
        if let pdf,let p = document?.page(at:a.page),let selection = p.selection(for:NSRange(location:a.offset,length:a.length)) {
            selection.color = .systemOrange.withAlphaComponent(0.5)
            pdf.highlightedSelections = [selection];pdf.go(to:selection)
        } else {decorate();jump(a)}
    }
}
