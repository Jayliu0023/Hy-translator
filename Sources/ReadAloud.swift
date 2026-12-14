import AppKit
import AVFoundation
import NaturalLanguage

enum EnglishPassage {
    static func clean(_ raw:String)->String {
        // Keep English punctuation, numbers and units, but never send Chinese to a voice.
        let text=raw.precomposedStringWithCompatibilityMapping
            .replacingOccurrences(of:"\u{00AD}",with:"")
            .replacingOccurrences(of:#"(?<=[a-z])-\s+(?=[a-z])"#,with:"",options:.regularExpression)
            .replacingOccurrences(of:#"[\p{Han}\p{Hiragana}\p{Katakana}\p{Hangul}\p{Bopomofo}\p{Cc}。、]+"#,with:" ",options:.regularExpression)
        guard text.range(of:"[a-zA-Z]",options:.regularExpression) != nil else{return ""}
        return oneLine(text)
    }

    static func chunks(_ text:String)->[String] {
        let tokenizer=NLTokenizer(unit:.sentence)
        tokenizer.setLanguage(.english);tokenizer.string=text
        var parts=[String]()
        tokenizer.enumerateTokens(in:text.startIndex..<text.endIndex) { range,_ in
            var rest=text[range]
            while !rest.isEmpty {
                // Bound inference latency and keep long selections inside Kokoro's token window.
                let limit=parts.isEmpty ? 100 : 190
                var end=rest.index(rest.startIndex,offsetBy:limit,limitedBy:rest.endIndex) ?? rest.endIndex
                if end<rest.endIndex,let space=rest[..<end].lastIndex(where:{$0.isWhitespace}),space>rest.startIndex {end=space}
                let chunk=oneLine(String(rest[..<end]))
                if !chunk.isEmpty {parts.append(chunk)}
                rest=rest[end...].drop(while:{$0.isWhitespace})
            }
            return true
        }
        return parts
    }
}

// Only one inference is outstanding. The next sentence is prepared during playback.
final class ReadAloud:NSObject,AVAudioPlayerDelegate,AVSpeechSynthesizerDelegate {
    static let voiceFolder=FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".local/share/hy-translator-tts/kokoro-v1")
    private let folder:URL
    private var process:Process?
    private var input:FileHandle?, output:FileHandle?
    private var player:AVAudioPlayer?, prepared:AVAudioPlayer?
    private var systemVoice:AVSpeechSynthesizer?
    private var remaining=ArraySlice<String>()
    private var inFlight:String?
    private var generation=0
    private(set) var passage=""
    var isActive:Bool {!passage.isEmpty}
    var changed:(()->Void)?
    var failed:(()->Void)?
    #if READER_TEST
    var volume:Float=0
    var playing:Bool {player?.isPlaying == true}
    var usingSystemVoice:Bool {systemVoice != nil}
    #endif

    init(folder:URL=ReadAloud.voiceFolder) {self.folder=folder;super.init()}

    func stop() {
        generation += 1
        player?.stop();player=nil;prepared=nil
        systemVoice?.delegate=nil;systemVoice?.stopSpeaking(at:.immediate);systemVoice=nil
        finishWorker()
        inFlight=nil;remaining=[];passage="";changed?()
    }
    private func finishWorker() {
        try? input?.close()
        if let process,process.isRunning {process.terminate()}
        process=nil;input=nil;output=nil
    }
    func toggle(_ raw:String) {
        let text=EnglishPassage.clean(raw)
        guard !text.isEmpty else{return}
        if passage==text {stop();return}
        stop()
        remaining=EnglishPassage.chunks(text)[...]
        guard !remaining.isEmpty else{return}
        passage=text;changed?()
        let job=Process(),requests=Pipe(),replies=Pipe()
        job.executableURL=folder.appendingPathComponent("speak")
        job.currentDirectoryURL=folder
        job.standardInput=requests;job.standardOutput=replies;job.standardError=FileHandle.nullDevice
        do {
            try job.run()
            process=job;input=requests.fileHandleForWriting;output=replies.fileHandleForReading
            generateNext()
        } catch {fallback()}
    }
    private static func readWave(_ file:FileHandle)->Data? {
        func read(_ length:Int)->Data? {
            var data=Data()
            while data.count<length {
                guard let bytes=try? file.read(upToCount:length-data.count),!bytes.isEmpty else{return nil}
                data.append(bytes)
            }
            return data
        }
        guard let header=read(4) else{return nil}
        let size=Int(header.withUnsafeBytes{$0.loadUnaligned(as:UInt32.self).littleEndian})
        guard (44...6_000_000).contains(size) else{return nil}
        return read(size)
    }
    private func generateNext() {
        guard let input,let output,let text=remaining.popFirst() else{return}
        let ticket=generation
        inFlight=text
        do {try input.write(contentsOf:Data((text+"\n").utf8))}
        catch {fallback();return}
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let wave=ReadAloud.readWave(output)
            DispatchQueue.main.async {
                guard let self,self.generation==ticket else{return}
                guard let wave,let audio=try? AVAudioPlayer(data:wave) else{self.fallback();return}
                #if READER_TEST
                audio.volume=self.volume
                #endif
                audio.delegate=self
                self.prepared=audio
                if self.remaining.isEmpty {self.finishWorker()}
                if self.player==nil {self.playReady()}
            }
        }
    }
    private func playReady() {
        guard let audio=prepared else{return}
        prepared=nil
        guard audio.play() else{fallback();return}
        player=audio;inFlight=nil
        generateNext()
    }
    func audioPlayerDidFinishPlaying(_ audio:AVAudioPlayer,successfully ok:Bool) {
        guard player === audio else{return}
        player=nil
        if prepared != nil {playReady()}
        else if systemVoice != nil {speakRemaining()}
        else if inFlight==nil {stop()}
    }
    private func fallback() {
        finishWorker()
        if let inFlight {remaining.insert(inFlight,at:remaining.startIndex);self.inFlight=nil}
        let synth=AVSpeechSynthesizer();synth.delegate=self;systemVoice=synth
        if player==nil {speakRemaining()}
    }
    private func speakRemaining() {
        guard let voice=AVSpeechSynthesisVoice(language:"en-US"),let synth=systemVoice,!remaining.isEmpty else {
            stop();failed?();return
        }
        let utterance=AVSpeechUtterance(string:remaining.joined(separator:" "))
        utterance.voice=voice
        #if READER_TEST
        utterance.volume=volume
        #endif
        synth.speak(utterance)
    }
    func speechSynthesizer(_ synth:AVSpeechSynthesizer,didFinish utterance:AVSpeechUtterance) {
        if synth === systemVoice {stop()}
    }
}
