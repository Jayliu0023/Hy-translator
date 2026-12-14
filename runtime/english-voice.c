// Isolate ONNX inference from the reader. One UTF-8 line in, one length-prefixed WAV out.
#include "c-api.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void) {
    SherpaOnnxOfflineTtsConfig config = {0};
    config.model.num_threads = 3;
    config.model.provider = "cpu";
    config.model.kokoro.model = "model.int8.onnx";
    config.model.kokoro.voices = "voices.bin";
    config.model.kokoro.tokens = "tokens.txt";
    config.model.kokoro.data_dir = "espeak-ng-data";
    config.model.kokoro.lang = "en-us";
    config.model.kokoro.length_scale = 1;
    config.max_num_sentences = 1;
    config.silence_scale = 0.5f;
    const SherpaOnnxOfflineTts *tts = SherpaOnnxCreateOfflineTts(&config);
    if (!tts) return 1;
    SherpaOnnxGenerationConfig voice = {0};
    voice.sid = 3; // af_heart in the pinned v1.0 voice table
    voice.speed = 1;
    voice.silence_scale = 0.5f;
    char *text = NULL;
    size_t size = 0;
    while (getline(&text, &size, stdin) > 0) {
        text[strcspn(text, "\r\n")] = 0;
        const SherpaOnnxGeneratedAudio *audio =
            SherpaOnnxOfflineTtsGenerateWithConfig(tts, text, &voice, NULL, NULL);
        if (!audio || !audio->samples || audio->n <= 0 || audio->n > 24000 * 120) return 2;
        uint32_t length = (uint32_t)SherpaOnnxWaveFileSize(audio->n);
        char *wav = malloc(length);
        if (!wav) return 3;
        SherpaOnnxWriteWaveToBuffer(audio->samples, audio->n, audio->sample_rate, wav);
        SherpaOnnxDestroyOfflineTtsGeneratedAudio(audio);
        if (fwrite(&length, sizeof length, 1, stdout) != 1 ||
            fwrite(wav, 1, length, stdout) != length || fflush(stdout)) return 4;
        free(wav);
    }
    free(text);
    SherpaOnnxDestroyOfflineTts(tts);
    return 0;
}
