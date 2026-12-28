// The extra reader for handwriting: runs PaddleOCR-VL on pictures that Pluck hands it, and nothing else.
//
//   scribe <model.gguf> <vision.gguf>
//
// Pictures come in on standard input: width and height as two 32-bit numbers, then three bytes for each pixel.
// Each is answered on standard output with a 32-bit length and that much text, or with 0xffffffff when it can't be read.
// It ends when its input does. A program of its own, so that its memory (over 2 GB) goes when it goes, and Pluck stays
// up should it ever fail. It is built without any networking: scripts/build-scribe.sh.
#include <cstdint>
#include <cstdio>
#include <string>
#include <vector>

#include "llama.h"
#include "mtmd-helper.h"
#include "mtmd.h"

namespace {

constexpr uint32_t failed = 0xffffffff;
constexpr uint32_t most_side = 8000;
constexpr int room = 8192, longest = 1500;

bool take(void * into, size_t bytes) { return fread(into, 1, bytes, stdin) == bytes; }

void answer(const std::string * text) {
    const uint32_t length = text ? static_cast<uint32_t>(text->size()) : failed;
    fwrite(&length, sizeof length, 1, stdout);
    if (text) fwrite(text->data(), 1, text->size(), stdout);
    fflush(stdout);
}

/// The model can get stuck and say one thing for ever. The last part, however long, three times in a row is enough.
size_t stuck(const std::string & text) {
    for (size_t part = 12; part * 3 <= text.size() && part <= 200; part++) {
        const char * end = text.data() + text.size();
        if (std::equal(end - part, end, end - 2 * part) && std::equal(end - part, end, end - 3 * part)) return part;
    }
    return 0;
}

struct Scribe {
    llama_model * model = nullptr;
    llama_context * context = nullptr;
    mtmd_context * eyes = nullptr;
    llama_sampler * sampler = nullptr;
    llama_batch_ext * batch = nullptr;

    bool open(const char * words, const char * vision) {
        auto m = llama_model_default_params();
        m.n_gpu_layers = 999;
        model = llama_model_load_from_file(words, m);
        if (!model) return false;
        auto c = llama_context_default_params();
        c.n_ctx = room;
        c.n_batch = 2048;
        c.n_threads = c.n_threads_batch = 4;
        context = llama_init_from_model(model, c);
        if (!context) return false;
        auto e = mtmd_context_params_default();
        e.use_gpu = true;
        e.print_timings = false;
        e.warmup = false;
        e.n_threads = 4;
        eyes = mtmd_init_from_file(vision, model, e);
        if (!eyes || !mtmd_support_vision(eyes)) return false;
        sampler = llama_sampler_chain_init(llama_sampler_chain_default_params());
        llama_sampler_chain_add(sampler, llama_sampler_init_greedy());
        batch = llama_batch_ext_init(context);
        return batch != nullptr;
    }

    bool read(uint32_t width, uint32_t height, const std::vector<unsigned char> & pixels, std::string & text) {
        llama_memory_clear(llama_get_memory(context), true);
        llama_sampler_reset(sampler);
        const std::string before = "<|begin_of_sentence|>User: ", after = "OCR:\nAssistant:\n";
        const mtmd_input_text first{before.data(), before.size(), false, true}, last{after.data(), after.size(), false, true};
        mtmd_bitmap * picture = mtmd_bitmap_init(width, height, pixels.data());
        const mtmd_input_part parts[] = {{&first, nullptr}, {nullptr, picture}, {&last, nullptr}};
        const mtmd_input_part * list[] = {&parts[0], &parts[1], &parts[2]};
        mtmd_input_chunks * chunks = mtmd_input_chunks_init();
        llama_pos place = 0;
        const bool seen = mtmd_tokenize_from_parts(eyes, chunks, list, 3, false) == 0
            && mtmd_helper_get_n_tokens(chunks) + longest < room
            && mtmd_helper_eval_chunks(eyes, context, chunks, 0, 0, 2048, true, &place) == 0;
        mtmd_input_chunks_free(chunks);
        mtmd_bitmap_free(picture);
        if (!seen) return false;

        const llama_vocab * vocab = llama_model_get_vocab(model);
        for (int n = 0; n < longest; n++) {
            const llama_token next = llama_sampler_sample(sampler, context, -1);
            if (llama_vocab_is_eog(vocab, next)) break;
            char piece[256];
            const int length = llama_token_to_piece(vocab, next, piece, sizeof piece, 0, false);
            if (length > 0) text.append(piece, static_cast<size_t>(length));
            if (const size_t part = stuck(text)) { text.resize(text.size() - 2 * part); break; }
            llama_batch_ext_clear(batch);
            const int32_t index = llama_batch_ext_add_token(batch, 0, next);
            if (index < 0) return false;
            llama_batch_ext_set_pos(batch, index, &place);
            llama_batch_ext_set_output_logits(batch, index, true);
            if (llama_process(context, LLAMA_PROCESS_TYPE_DECODE, batch) != 0) return false;
            place++;
        }
        return true;
    }
};

}  // namespace

int main(int count, char ** words) {
    if (count != 3) return 2;
    llama_log_set([](ggml_log_level, const char *, void *) {}, nullptr);
    mtmd_helper_log_set([](ggml_log_level, const char *, void *) {}, nullptr);
    llama_backend_init();
    Scribe scribe;
    if (!scribe.open(words[1], words[2])) return 1;
    uint32_t size[2];
    while (take(size, sizeof size)) {
        if (size[0] == 0 || size[1] == 0 || size[0] > most_side || size[1] > most_side) return 1;
        std::vector<unsigned char> pixels(static_cast<size_t>(size[0]) * size[1] * 3);
        if (!take(pixels.data(), pixels.size())) return 1;
        std::string text;
        answer(scribe.read(size[0], size[1], pixels, text) ? &text : nullptr);
    }
    // macOS takes everything back faster than the libraries would.
    _Exit(0);
}
