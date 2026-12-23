#include <onnxruntime_cxx_api.h>

#include <algorithm>
#include <array>
#include <charconv>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <stdexcept>
#include <utility>
#include <vector>

namespace {
constexpr int imageSide = 1024;
constexpr int maskSide = 256;
constexpr int maskCount = 3;
constexpr int maskPixels = maskSide * maskSide;
constexpr int maximumDimension = 4096;

int integer(const char* text) {
    int value = 0;
    const auto end = text + std::strlen(text);
    const auto result = std::from_chars(text, end, value);
    if (result.ec != std::errc{} || result.ptr != end) {
        throw std::runtime_error("Expected an integer argument");
    }
    return value;
}

// Resize RGB to 1024×1024 with a separable triangle filter. Downsampling
// widens the filter to avoid aliasing; alpha is ignored as in the prototype.
std::vector<uint8_t> resizeAxis(const std::vector<uint8_t>& source,
                                int width, int height, int channels, bool horizontal) {
    const int inputSide = horizontal ? width : height;
    const int outputWidth = horizontal ? imageSide : width;
    const int outputHeight = horizontal ? height : imageSide;
    std::vector<uint8_t> result(outputWidth * outputHeight * 3);
    const double scale = double(inputSide) / imageSide;
    const double radius = std::max(1.0, scale);
    for (int position = 0; position < imageSide; ++position) {
        const double center = (position + 0.5) * scale - 0.5;
        const int first = std::max(0, int(std::ceil(center - radius)));
        const int last = std::min(inputSide - 1, int(std::floor(center + radius)));
        std::vector<double> weights;
        double total = 0;
        for (int i = first; i <= last; ++i) {
            const double weight = std::max(0.0, 1.0 - std::abs(i - center) / radius);
            weights.push_back(weight);
            total += weight;
        }
        const int lines = horizontal ? height : width;
        for (int line = 0; line < lines; ++line) {
            std::array<double, 3> rgb{};
            for (int i = first; i <= last; ++i) {
                const int offset = (horizontal ? line * width + i : i * width + line) * channels;
                for (int c = 0; c < 3; ++c) {
                    rgb[c] += source[offset + c] * weights[i - first];
                }
            }
            const int outputOffset = (horizontal ? line * outputWidth + position : position * outputWidth + line) * 3;
            for (int c = 0; c < 3; ++c) {
                result[outputOffset + c] = uint8_t(std::round(rgb[c] / total));
            }
        }
    }
    return result;
}

std::vector<float> preprocess(const std::vector<uint8_t>& rgba, int width, int height) {
    const auto horizontal = resizeAxis(rgba, width, height, 4, true);
    const auto rgb = resizeAxis(horizontal, imageSide, height, 3, false);
    constexpr std::array<float, 3> mean{0.485f, 0.456f, 0.406f};
    constexpr std::array<float, 3> deviation{0.229f, 0.224f, 0.225f};
    constexpr int pixels = imageSide * imageSide;
    std::vector<float> input(3 * pixels);
    for (int c = 0; c < 3; ++c) {
        for (int i = 0; i < pixels; ++i) {
            input[c * pixels + i] = (rgb[i * 3 + c] / 255.0f - mean[c]) / deviation[c];
        }
    }
    return input;
}

struct Prompt {
    std::vector<float> points;
    std::vector<int64_t> labels;

    void add(int x, int y, int width, int height) {
        if (x < 0 || x >= width || y < 0 || y >= height) {
            throw std::runtime_error("Point is outside the image");
        }
        points.push_back((x + 0.5f) * imageSide / width);
        points.push_back((y + 0.5f) * imageSide / height);
        labels.push_back(labels.empty() ? 1 : 0);
    }

    bool read(int width, int height) {
        // arm64 macOS is little-endian. EOF is valid only between requests.
        uint32_t count;
        const auto bytes = std::fread(&count, 1, sizeof(count), stdin);
        if (!bytes && std::feof(stdin) && !std::ferror(stdin)) return false;
        std::array<uint32_t, 11> pixels;
        if (bytes != sizeof(count) || count == 0 || count > pixels.size() ||
            std::fread(pixels.data(), sizeof(uint32_t), count, stdin) != count) {
            throw std::runtime_error("Invalid or incomplete point request");
        }
        points.clear();
        labels.clear();
        for (uint32_t i = 0; i < count; ++i) {
            if (pixels[i] >= uint32_t(width * height)) throw std::runtime_error("Point is outside the image");
            add(pixels[i] % width, pixels[i] / width, width, height);
        }
        return true;
    }
};

void writeResult(const std::vector<Ort::Value>& result);

void segment(const std::filesystem::path& models, int width, int height, Prompt& prompt, bool stream) {
    Ort::Env env(ORT_LOGGING_LEVEL_ERROR, "StudioSegmenter");
    env.DisableTelemetryEvents();
    Ort::SessionOptions options;
    options.SetIntraOpNumThreads(5).SetInterOpNumThreads(1);
    const auto memory = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
    const Ort::RunOptions runOptions;

    const int64_t imageShape[] = {1, 3, imageSide, imageSide};
    const char* encoderInputs[] = {"pixel_values"};
    const char* embeddings[] = {"image_embeddings.0", "image_embeddings.1", "image_embeddings.2"};
    Ort::AllocatorWithDefaultOptions allocator;
    std::vector<Ort::Value> inputs;
    {
        std::vector<uint8_t> rgba(size_t(width) * height * 4);
        if (std::fread(rgba.data(), 1, rgba.size(), stdin) != rgba.size() ||
            (!stream && std::fgetc(stdin) != EOF) || std::ferror(stdin)) {
            throw std::runtime_error("Expected exactly width*height*4 RGBA bytes on stdin");
        }
        auto image = preprocess(rgba, width, height);
        auto imageTensor = Ort::Value::CreateTensor<float>(memory, image.data(), image.size(), imageShape, 4);
        Ort::Session encoder(env, (models / "vision_encoder.onnx").c_str(), options);
        auto encoded = encoder.Run(runOptions, encoderInputs, &imageTensor, 1, embeddings, 3);
        // Encoder outputs share the encoder's arena. Keep only the three tensors between clicks.
        if (!stream) {
            inputs = std::move(encoded);
        } else {
            for (const auto& feature : encoded) {
                const auto info = feature.GetTensorTypeAndShapeInfo();
                const auto shape = info.GetShape();
                auto tensor = Ort::Value::CreateTensor(allocator, shape.data(), shape.size(), info.GetElementType());
                std::memcpy(tensor.GetTensorMutableRawData(), feature.GetTensorRawData(), feature.GetTensorSizeInBytes());
                inputs.push_back(std::move(tensor));
            }
        }
    }

    const int64_t boxShape[] = {1, 0, 4};
    float unusedBox = 0;
    const char* decoderInputs[] = {embeddings[0], embeddings[1], embeddings[2],
                                  "input_points", "input_labels", "input_boxes"};
    const char* decoderOutputs[] = {"iou_scores", "pred_masks"};
    Ort::Session decoder(env, (models / "prompt_encoder_mask_decoder.onnx").c_str(), options);
    while (!stream || prompt.read(width, height)) {
        auto& points = prompt.points;
        auto& labels = prompt.labels;
        const int64_t pointCount = int64_t(labels.size());
        const int64_t pointShape[] = {1, 1, pointCount, 2};
        const int64_t labelShape[] = {1, 1, pointCount};
        inputs.push_back(Ort::Value::CreateTensor<float>(memory, points.data(), points.size(), pointShape, 4));
        inputs.push_back(Ort::Value::CreateTensor<int64_t>(memory, labels.data(), labels.size(), labelShape, 3));
        inputs.push_back(Ort::Value::CreateTensor<float>(memory, &unusedBox, 0, boxShape, 3));
        writeResult(decoder.Run(runOptions, decoderInputs, inputs.data(), inputs.size(), decoderOutputs, 2));
        if (!stream) break;
        inputs.erase(inputs.begin() + 3, inputs.end());
    }
}

void writeResult(const std::vector<Ort::Value>& result) {
    if (result[0].GetTensorTypeAndShapeInfo().GetElementCount() != maskCount ||
        result[1].GetTensorTypeAndShapeInfo().GetElementCount() != maskCount * maskPixels) {
        throw std::runtime_error("Unexpected model output size");
    }
    const float* scores = result[0].GetTensorData<float>();
    const float* logits = result[1].GetTensorData<float>();
    std::vector<uint8_t> packet(maskCount * sizeof(float) + maskCount * maskPixels);
    static_assert(sizeof(float) == 4);
    for (int i = 0; i < maskCount; ++i) {
        if (!std::isfinite(scores[i])) throw std::runtime_error("Invalid model score");
    }
    // arm64 macOS is little-endian. Same wire format as photo-ai/server.py.
    std::memcpy(packet.data(), scores, maskCount * sizeof(float));
    for (int i = 0; i < maskCount * maskPixels; ++i) {
        if (!std::isfinite(logits[i])) throw std::runtime_error("Invalid model mask");
        packet[maskCount * sizeof(float) + i] = uint8_t(std::clamp(logits[i] * 46 + 128, 0.0f, 255.0f));
    }
    if (std::fwrite(packet.data(), 1, packet.size(), stdout) != packet.size() || std::fflush(stdout) != 0) {
        throw std::runtime_error("Could not write model output");
    }
}
}  // namespace

int main(int argc, char** argv) {
    try {
        const bool stream = argc == 5 && std::strcmp(argv[4], "--stream") == 0;
        if (!stream && (argc < 6 || (argc - 6) % 2 != 0)) {
            throw std::runtime_error("Usage: StudioSegmenter /absolute/SAM width height x y [excludedX excludedY ...]");
        }
        const std::filesystem::path models(argv[1]);
        const int width = integer(argv[2]);
        const int height = integer(argv[3]);
        if (!models.is_absolute() || width < 1 || height < 1 || width > maximumDimension || height > maximumDimension) {
            throw std::runtime_error("Invalid model directory or image dimensions");
        }
        Prompt prompt;
        for (int i = 4; !stream && i < argc; i += 2) {
            const int x = integer(argv[i]);
            const int y = integer(argv[i + 1]);
            prompt.add(x, y, width, height);
        }
        segment(models, width, height, prompt, stream);
        return 0;
    } catch (const std::exception& error) {
        std::fprintf(stderr, "StudioSegmenter: %s\n", error.what());
        return 1;
    }
}
