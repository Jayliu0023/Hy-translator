from pathlib import Path
import re,sys
src=Path(sys.argv[1])
out=Path(sys.argv[2])
intro="""// Hy-translator · iPad
// Paste this complete file over ContentView.swift in a new Swift Playground App.
// Keep the generated MyApp.swift file.
import SwiftUI
import UIKit
import Foundation
import PDFKit
import UniformTypeIdentifiers
import AVFoundation
import CryptoKit
#if !targetEnvironment(macCatalyst)
import Translation
#endif

struct ContentView: View {
    var body: some View {
        if #available(iOS 18.0, *) {
            ReaderRoot()
        } else {
            Text("请使用 iPadOS 18 或以上版本")
        }
    }
}

@available(iOS 18.0, *)
struct ReaderRoot: View {
    @StateObject private var reader = Reader()
    @Environment(\\.scenePhase) private var phase
    var body: some View {
        ReaderScreen(reader:reader)
            .tint(Color.hy)
            .onChange(of:phase) { _,new in
                if new != .active { reader.flush() }
                if new == .background { reader.voice.stop() }
            }
    }
}
"""
parts=[intro]
for name in ['Storage','LocalTranslation','Reader','Pages','TranslationCard','Sidebar','Example','DeviceGuide','HyTranslator']:
    body=(src/(name+'.swift')).read_text()
    if name=='HyTranslator': body=body[body.index('struct ReaderScreen:'):]
    body=re.sub(r'(?m)^import .+\n','',body)
    body=body.replace('#if !targetEnvironment(macCatalyst)\n#endif','')
    body=re.sub(r'(?m)^(struct |enum |@MainActor$|extension Color )',r'@available(iOS 18.0, *)\n\1',body)
    parts.append('// MARK: - '+name+'\n'+body.strip()+'\n')
out.write_text('\n'.join(parts))
