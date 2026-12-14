import UIKit
import PDFKit

enum Example {
    static let sentence = "Water freezes at zero degrees Celsius."
    static func create(in folder: URL) throws -> URL {
        let file=folder.appendingPathComponent("First read.pdf")
        let bounds=CGRect(x:0,y:0,width:612,height:792)
        let pages=[
            ("Reading on iPad",sentence,"Press and hold an English word. Drag either selection handle to translate a longer passage. Tap the speaker to hear the original text."),
            ("Finding a passage","A bookmark saves your reading position.","Open the outline to return to the first page. Search for water to find both mentions in this document.")
        ]
        let data=UIGraphicsPDFRenderer(bounds:bounds).pdfData { context in
            for (i,info) in pages.enumerated() {
                context.beginPage()
                func line(_ text:String,_ y:CGFloat,_ font:UIFont,_ color:UIColor) {
                    (text as NSString).draw(in:CGRect(x:54,y:y,width:504,height:160),withAttributes:[.font:font,.foregroundColor:color])
                }
                let green=UIColor(red:0.04,green:0.42,blue:0.31,alpha:1)
                line("HY-TRANSLATOR     /     READING GUIDE",54,.systemFont(ofSize:12,weight:.bold),green)
                line(info.0,112,.systemFont(ofSize:34,weight:.bold),.black)
                green.setFill()
                context.cgContext.fill(CGRect(x:54,y:174,width:504,height:2))
                line(info.1,223,UIFont(name:"Georgia",size:22) ?? .systemFont(ofSize:22),.black)
                line(info.2,332,UIFont(name:"Georgia",size:18) ?? .systemFont(ofSize:18),.darkGray)
                line("Hy-translator     /     \(i+1)",730,.systemFont(ofSize:12),green)
            }
        }
        guard let doc=PDFDocument(data:data) else {throw ReaderError.format}
        let root=PDFOutline()
        for (i,info) in pages.enumerated() {
            guard let page=doc.page(at:i) else {throw ReaderError.format}
            let item=PDFOutline();item.label=info.0
            item.destination=PDFDestination(page:page,at:CGPoint(x:0,y:792))
            root.insertChild(item,at:i)
        }
        doc.outlineRoot=root
        guard doc.write(to:file) else {throw ReaderError.format}
        return file
    }
}
