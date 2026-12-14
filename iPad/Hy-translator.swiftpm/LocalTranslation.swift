import SwiftUI
#if !targetEnvironment(macCatalyst)
import Translation
#endif

struct TranslationRequest: Equatable, Identifiable {
    let id = UUID()
    let text: String
}

// A new view identity per request keeps TranslationSession within its SwiftUI task.
struct LocalTranslation: View {
    let request: TranslationRequest
    let finish: (UUID, String?, String?) -> Void
    var body: some View {
        #if targetEnvironment(macCatalyst) || IPAD_CHECK
        Color.clear.onAppear { finish(request.id, nil, "此测试环境不提供 Apple 翻译。") }
        #else
        Color.clear.translationTask(source: Locale.Language(identifier: "en"),
                                    target: Locale.Language(identifier: "zh-Hans")) { session in
            do {
                try await session.prepareTranslation()
                try Task.checkCancellation()
                let result = try await session.translate(request.text)
                try Task.checkCancellation()
                await MainActor.run { finish(request.id, result.targetText, nil) }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    finish(request.id, nil, "请确认已下载英语和简体中文语言包，再点重试。\n" + error.localizedDescription)
                }
            }
        }
        #endif
    }
}
