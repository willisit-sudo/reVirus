#pragma once

#include <fstream>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>
#include "amiga_recomp/chipset.hpp"

// Optional, frame-indexed hardware input for reproducible gameplay checks.
class Replay {
public:
    explicit Replay(const char* path) {
        if (!path) return;
        std::ifstream file(path);
        if (!file) throw std::runtime_error("cannot open input replay");
        std::string line;
        while (std::getline(file, line)) {
            if (line.empty() || line[0] == '#') continue;
            std::istringstream fields(line);
            Event event{};
            std::string kind;
            if (!(fields >> event.frame >> kind) || event.frame == 0 ||
                (!events_.empty() && event.frame < events_.back().frame))
                throw std::runtime_error("input replay frames must be positive and ordered");
            event.mouse = kind == "mouse";
            if (kind == "key") {
                std::string code;
                if (!(fields >> code >> event.a)) throw std::runtime_error("invalid key replay event");
                std::size_t end;
                event.code = std::stoul(code, &end, 0);
                if (end != code.size() || event.code > 127 || (event.a != 0 && event.a != 1))
                    throw std::runtime_error("invalid replay key code or state");
            } else if (event.mouse) {
                if (!(fields >> event.a >> event.b >> event.c >> event.d) ||
                    (event.c != 0 && event.c != 1) || (event.d != 0 && event.d != 1))
                    throw std::runtime_error("invalid mouse replay event");
            } else throw std::runtime_error("unknown input replay event");
            std::string trailing;
            if (fields >> trailing) throw std::runtime_error("unexpected input replay field");
            events_.push_back(event);
        }
    }

    void apply(std::uint64_t frame, arecomp::Chipset& chipset) {
        while (position_ < events_.size() && events_[position_].frame <= frame) {
            const Event& event = events_[position_++];
            if (event.mouse) chipset.set_mouse(event.a, event.b, event.c != 0, event.d != 0);
            else chipset.set_key(static_cast<arecomp::u8>(event.code), event.a != 0);
        }
    }

private:
    struct Event {
        std::uint64_t frame;
        unsigned long code;
        bool mouse;
        int a, b, c, d;
    };
    std::vector<Event> events_;
    std::size_t position_ = 0;
};
