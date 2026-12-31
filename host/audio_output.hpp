#pragma once

#include <cstdio>
#include <fstream>
#include <limits>
#include <vector>
#include "amiga_recomp/platform.hpp"

// Host presentation and optional capture of the original game's sample stream.
class AudioOutput {
public:
    AudioOutput(arecomp::Platform* platform, const char* capture) : platform_(platform) {
        samples_.reserve(1024);
        if (capture) {
            capture_.open(capture, std::ios::binary | std::ios::trunc);
            if (!capture_) std::fprintf(stderr, "[audio] cannot open capture %s\n", capture);
            else write_header(0);
        }
    }

    ~AudioOutput() { finish(); }

    void sample(arecomp::s16 left, arecomp::s16 right) {
        samples_.push_back(left);
        samples_.push_back(right);
        ++frames_;
        if (samples_.size() == 1024) flush();
    }

    void finish() {
        flush();
        if (capture_.is_open()) {
            capture_.seekp(0);
            write_header(captured_bytes_);
            capture_.close();
        }
    }

    std::uint64_t frames() const { return frames_; }

private:
    void word(std::uint32_t value, unsigned bytes) {
        for (unsigned i = 0; i < bytes; ++i) capture_.put(static_cast<char>(value >> (8 * i)));
    }

    void write_header(std::uint32_t size) {
        capture_.write("RIFF", 4); word(size + 36, 4);
        capture_.write("WAVEfmt ", 8); word(16, 4); word(1, 2); word(2, 2);
        word(48000, 4); word(48000 * 4, 4); word(4, 2); word(16, 2);
        capture_.write("data", 4); word(size, 4);
    }

    void flush() {
        if (samples_.empty()) return;
        if (platform_) platform_->queue_audio(samples_.data(), samples_.size() / 2);
        if (capture_.is_open() && capture_) {
            const auto bytes = static_cast<std::uint32_t>(samples_.size() * 2);
            if (captured_bytes_ > std::numeric_limits<std::uint32_t>::max() - 36 - bytes) {
                std::fprintf(stderr, "[audio] WAV capture reached its size limit\n");
                capture_.seekp(0); write_header(captured_bytes_); capture_.close();
            } else {
                for (auto value : samples_) word(static_cast<std::uint16_t>(value), 2);
                captured_bytes_ += bytes;
            }
        }
        samples_.clear();
    }

    arecomp::Platform* platform_;
    std::ofstream capture_;
    std::vector<arecomp::s16> samples_;
    std::uint32_t captured_bytes_ = 0;
    std::uint64_t frames_ = 0;
};
