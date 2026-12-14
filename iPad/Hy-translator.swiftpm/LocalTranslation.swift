import SwiftUI
#if !targetEnvironment(macCatalyst)
import Translation
#endif

struct TranslationRequest: Equatable, Identifiable, Sendable {
    let id = UUID()
    let text: String
}

struct LocalTranslation: View {
    let request: TranslationRequest
    let finish: @MainActor @Sendable (UUID, String?, String?) -> Void

    var body: some View {
        #if targetEnvironment(macCatalyst) || IPAD_CHECK
        Color.clear.onAppear { finish(request.id, nil, "此测试环境不提供 Apple 翻译。") }
        #else
        Color.clear.translationTask(source: Locale.Language(identifier: "en"),
                                    target: Locale.Language(identifier: "zh-Hans"),
                                    action: Self.action(for: request, finish: finish))
        #endif
    }

    #if !targetEnvironment(macCatalyst)
    // Keep the session inside the translation task. Only send plain values to the UI.
    nonisolated private static func action(
        for request: TranslationRequest,
        finish: @escaping @MainActor @Sendable (UUID, String?, String?) -> Void
    ) -> @Sendable (TranslationSession) async -> Void {
        return { session in
            do {
                try await session.prepareTranslation()
                try Task.checkCancellation()
                let translated = try await session.translate(request.text).targetText
                try Task.checkCancellation()
                await finish(request.id, translated, nil)
            } catch {
                guard !Task.isCancelled else { return }
                let message = "请确认已下载英语和简体中文语言包，再点重试。\n" + error.localizedDescription
                await finish(request.id, nil, message)
            }
        }
    }
    #endif
}
