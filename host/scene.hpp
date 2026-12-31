#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <unordered_map>
#include <vector>
#include "amiga_recomp/runtime.hpp"
#include "amiga_recomp/chipset.hpp"

namespace arecomp {

// Capture camera-space vertices before the 68000 truncates x/z and y/z.
// Keep the original painter order, including shadows and point effects.
class SceneRenderer {
    struct Vertex { float x, y, z; };
    struct Face {
        Vertex v[4]{};
        unsigned count = 3, ink = 0;
        // Zero follows the camera, negative snaps, positive indexes starts.
        int motion = 0;
        bool distant = false, plume = false, replaced = false;
        u32 record = 0; // First vertex pointer in the model face table.
    };
    // A presentation may rebuild the banked hull while the next guest
    // update is in progress. Keep radar and aim on the completed geometry.
    struct Contact {
        std::array<s16,6> state{};
        u32 callback=0;
    };
    struct Scene {
        std::vector<Face> faces;
        std::vector<u8> indices;
        std::unordered_map<u64,Vertex> positions;
        std::vector<std::array<Vertex,3>> starts;
        std::array<int,3> eye{};
        std::array<Vertex,128> travel{};
        std::array<Contact,128> contacts{};
        unsigned contactCount=0;
        int hullY=0;
        u64 frame = 0;
        u64 serial = 0;
        bool title = false;
    };
    Scene pending, latest, previous;
    std::unordered_map<u32, Vertex> vertices;
    std::unordered_map<u32, Face> queue;
    bool collecting = false;
    int dot_x = 0, dot_y = 0;
    u32 dot_mask = 0;
    int dot_height = 1;
    Framebuffer output;
    std::vector<u32> last_frame;
    u64 last_serial = 0;

    static Vertex screen(float x, float y) { return {x-160, y-70, 256}; }
    static int word(u32 v) { return static_cast<s16>(v); }

    static u8 pixel(const GuestMemory& mem, u32 base, int x, int y) {
        const u32 addr = base + y * 40 + x / 8;
        u8 index = 0;
        for (int n = 0; n < 4; ++n)
            index |= ((mem.peek8(addr + n*8000) >> (7-(x&7))) & 1) << n;
        return index;
    }

    // At 0x62508 the original game has already selected the model and
    // matrix. Copy them before its unsigned local-box and collision tests.
    struct Craft {
        Vertex origin;
        u32 model, slot;
        std::array<int,9> matrix;
        Vertex rotate(int x, int y, int z) const {
            auto component = [&](int n) {
                // MULS, SWAP, ADD.W: round each product separately.
                return float(2*((x*matrix[n]>>16)+(y*matrix[n+1]>>16)+(z*matrix[n+2]>>16)));
            };
            return {component(0),component(3),component(6)};
        }
    };
    std::vector<Craft> distant;
    std::unordered_map<u32,u32> slots;
    u32 actor = 0;
    std::array<Vertex,128> before{};
    std::array<bool,128> seen{};
    struct Trace {Vertex end, travel; bool plume=false;};
    std::unordered_map<u32,Trace> traces;
    Trace particle{}, dot{};
    // Object iteration leaves A6 just past the 20-byte object. Capture
    // the start each visit, including when a removed slot is refilled.
    static Vertex position(const GuestMemory& mem,u32 address){
        return {float(mem.peek16(address)),float(s16(mem.peek16(address+2))),float(mem.peek16(address+4))};
    }
    static Vertex difference(Vertex a,Vertex b){
        return {float(s16(int(a.x-b.x))),float(s16(int(a.y-b.y))),float(s16(int(a.z-b.z)))};
    }
    float lastPhase = -1;

    void captureCraft(const M68kState& cpu, const GuestMemory& mem, bool patrol=false) {
        const int x = word(cpu.d[0]-mem.peek16(0x107e));
        const int y = word(cpu.d[1]-mem.peek16(0x1080));
        const int z = word(cpu.d[2]-mem.peek16(0x1082)+0xe00);
        if (!surround && !patrol && x>=-0x680 && x<0x680 && z>=0x800 && z<0x1400) return;
        if (surround){
            if (std::abs(x)>horizon*256 || std::abs(z)>horizon*256)return;
        } else if (z<512 || z>distance*256 || std::abs(x)>z*5/8+512 ||
            y < -z*70/256-512 || y > z*114/256+512) return;
        // $62c04 only queues a radar mark. Use the same model and rotation
        // as $62ce6 and $62df0, without changing the guest's patrol state.
        Craft c{{float(x),float(y),float(z)},patrol?0x4c73au:cpu.a[5],cpu.a[6],{}};
        const u32 rotation=patrol?0x1084u:cpu.a[4];
        if (c.model<0x4b500 || c.model>=0x4d970) return;
        for (int i=0;i<9;++i) c.matrix[i]=word(mem.peek16(rotation+2*i));
        distant.push_back(c);
    }

    // Vertex scratch addresses are reused for every ship. Pair a vertex
    // with its object slot and model, including during a near/far handoff.
    void track(Face& face, u32 slot, u32 model, u32 record, const GuestMemory& mem, bool shadow=false) {
        if (slot>=0xbd04+20 && slot<=0xbd04+128*20){
            face.v[3]=pending.travel[(slot-0xbd04)/20-1];
            if(shadow)face.v[3].y=0;
        }
        if (!slot || !smooth) return;
        std::array<Vertex,3> from{};
        bool match = true;
        for (int i=0;i<3;++i) {
            const u64 key = (u64(slot)<<40) | (u64(model)<<16) |
                            (mem.peek32(record+4*i)&0xfffcu) | u64(shadow);
            pending.positions[key]=face.v[i];
            auto old=latest.positions.find(key);
            if (old==latest.positions.end()) { match=false; continue; }
            const auto v=old->second, w=face.v[i];
            if (std::abs(v.x-w.x)>1024 || std::abs(v.y-w.y)>1024 ||
                std::abs(v.z-w.z)>1024) match=false;
            from[i]=v;
        }
        if (match) {
            pending.starts.push_back(from);
            face.motion=int(pending.starts.size());
        } else face.motion=-1;
    }

    void drawCraft(const GuestMemory& mem, const Craft& c) {
        const u32 model=c.model;
        const unsigned count=mem.peek16(model+2)+1, faces=mem.peek16(model+4)+1;
        if (count>32 || faces>64) return;
        auto vectorAt=[&](u32 p) {
            return c.rotate(word(mem.peek16(p)),word(mem.peek16(p+2)),word(mem.peek16(p+4)));
        };
        Vertex points[32];
        for (unsigned i=0;i<count;++i) {
            auto v=vectorAt(model+8+i*6);
            points[i]={c.origin.x+v.x,c.origin.y+v.y,c.origin.z+v.z};
        }
        u32 record=model+mem.peek16(model+6);
        for (unsigned i=0;i<faces;++i,record+=22) {
            const auto n=vectorAt(record);
            Face f;
            f.record=record+6;
            f.ink=mem.peek16(record+20)&31;
            for (unsigned j=0;j<3;++j) {
                const u32 offset=mem.peek32(record+6+j*4)-0x1104;
                if (offset%8 || offset/8>=count) return;
                f.v[j]=points[offset/8];
            }
            track(f,c.slot,model,record+6,mem);
            if (surround || n.x*c.origin.x+n.y*c.origin.y+n.z*c.origin.z<=0) {
                f.distant=true;
                pending.faces.push_back(f);
            }
        }
    }

    // Coordinates are in 1/256-tile units. The original eye is 14 tiles
    // behind the tracked position. Only the map indices wrap, never depth.
    struct Landscape {
        const GuestMemory& memory;
        u32 flags, heights;
        int eyeX, eyeY, eyeZ, baseWidth;

        explicit Landscape(const GuestMemory& m) : memory(m),
            flags(m.peek32(0x1032)), heights(m.peek32(0x1036)),
            eyeX(m.peek16(0x107e)), eyeY(word(m.peek16(0x1080))),
            eyeZ(int(m.peek16(0x1082))-14*256), baseWidth(m.peek16(0x65852)>>8) {}

        struct Sample { Vertex point; unsigned ink; };

        Sample sample(int column, int row) const {
            const unsigned x = unsigned(column)&255, z = unsigned(row)&255;
            const unsigned index = z*256+x;
            // Height and palette rules of 0x6584e, including the launch pad.
            int level = int(memory.peek8(heights+index))*8 - 0x298;
            unsigned ink;
            if (z<9 && x<unsigned(baseWidth)) {
                if (x<9) level = 0x420;
                ink = memory.peek8(0x657b4+z*8+x);
            } else {
                ink = level>=0x560 ? 8 : level>0x510 ? 7 : 9+((unsigned(level)>>3)&3);
            }
            if (memory.peek8(flags+index)&0x20)
                ink = memory.peek16(0x65578+((unsigned(level)>>2)&14));
            return {{float(column*256-eyeX),float(level-eyeY),float(row*256-eyeZ)},ink};
        }
    };

    // Read the same model records as 0x6766a without queuing extra game
    // objects or consuming any of the original simulation's time.
    void sceneryModel(const GuestMemory& mem, u32 model, Vertex origin, unsigned rotation=0) {
        if (model<0x4b500 || model>=0x4d970) return;
        const unsigned count = mem.peek16(model+2)+1;
        const unsigned faces = mem.peek16(model+4)+1;
        if (count>32 || faces>64) return;
        Vertex points[32];
        for (unsigned i=0; i<count; ++i) {
            const u32 address = model+8+i*6;
            const int x = word(mem.peek16(address));
            const int y = word(mem.peek16(address+2));
            const int z = word(mem.peek16(address+4));
            auto transform = [&](u32 matrix) {
                return (x*word(mem.peek16(matrix)) + y*word(mem.peek16(matrix+2)) +
                        z*word(mem.peek16(matrix+4)))/32768.f;
            };
            if (rotation==11) {
                points[i] = {origin.x+transform(0x109c),origin.y+transform(0x10a2),
                             origin.z+transform(0x10a8)};
            } else if (rotation==12) {
                // 0x64e34 passes a zero pitch and 1/64 turn per game tick.
                const u32 phase = (mem.peek16(0xc9f4)&63)*32;
                const float sn = word(mem.peek16(0x4dbd0+phase))/32768.f;
                const float cs = word(mem.peek16(0x4dbd0+((phase+512)&2047)))/32768.f;
                points[i] = {origin.x+x*cs+z*sn,origin.y+y,origin.z-x*sn+z*cs};
            } else points[i] = {origin.x+x,origin.y+y,origin.z+z};
        }
        // Each record has a six-byte normal, three vertex pointers and a colour.
        u32 record = model+6+mem.peek16(model+6);
        for (unsigned i=0; i<faces; ++i, record+=22) {
            Face f;
            f.record=record;
            f.ink = mem.peek32(record+12)&31;
            for (unsigned j=0; j<3; ++j) {
                const u32 offset = mem.peek32(record+j*4)-0x1104;
                if (offset%8 || offset/8>=count) return;
                f.v[j] = points[offset/8];
            }
            if (rotation) {
                const auto& a = f.v[0];
                const auto& b = f.v[1];
                const auto& c = f.v[2];
                const float area = a.x*(b.y*c.z-b.z*c.y)+a.y*(b.z*c.x-b.x*c.z)+a.z*(b.x*c.y-b.y*c.x);
                if (!surround && area>0) continue;
            }
            pending.faces.push_back(f);
        }
    }

    void scenery(const Landscape& map, int row, int radius) {
        const int center = map.eyeX/256;
        const int left = (map.eyeX-0x480)>>8;
        const int depth = row*256-map.eyeZ;
        if (!surround && depth<512) return;
        for (int col=center-radius; col<=center+radius; ++col) {
            const auto& mem = map.memory;
            const unsigned kind = mem.peek8(map.flags+(row&255)*256+(col&255))&63;
            const unsigned type = kind&31;
            if (!type) continue;
            // Skip scenery already emitted by the original 11 by 10 inner
            // grid. Its two rotating landmarks clamp their last depth bucket.
            if (col>=left && col<=left+10 && depth>0x900 && depth<=0x1300 &&
                (depth<0x1300 || type==11 || type==12)) continue;
            Vertex anchor = map.sample(col,row).point;
            if (anchor.y < -0xd00) continue;
            if (type==11) {
                Vertex top = anchor;
                top.y -= 0x150;
                sceneryModel(mem,0x4d1c8,top,11);
            }
            if (type==12) sceneryModel(mem,0x4b73c,anchor,12);
            else sceneryModel(mem,mem.peek32(0x65074+4*kind),anchor);
        }
    }

    // Each original row is followed by the game's objects in that depth
    // bucket. Keep these boundaries, even when filling the entire frustum.
    void terrainRows(const GuestMemory& mem, int farRow, int nearRow) {
        Landscape map(mem);
        const int center = map.eyeX/256;
        for (int row=farRow; row>nearRow; --row) {
            const int depth = row*256-map.eyeZ;
            if (!surround && depth<=256) break;
            const int radius = surround ?
                int(std::sqrt(std::max(0.,double(horizon*horizon)-std::pow(depth/256.,2))))+2 :
                (depth*160)/(256*256)+2;
            auto right = map.sample(center+radius,row);
            auto nearRight = map.sample(center+radius,row-1);
            for (int col=center+radius-1; col>=center-radius; --col) {
                auto left = map.sample(col,row);
                auto nearLeft = map.sample(col,row-1);
                Face f;
                f.count = 4;
                f.ink = right.ink;
                f.v[0] = right.point;
                f.v[1] = left.point;
                f.v[2] = nearLeft.point;
                f.v[3] = nearRight.point;
                pending.faces.push_back(f);
                right = left;
                nearRight = nearLeft;
            }
            scenery(map,row-1,radius);
            // The camera is rarely exactly on a tile boundary.
            while (!distant.empty() && distant.back().origin.z >= depth-256) {
                drawCraft(mem,distant.back());
                distant.pop_back();
            }
        }
    }

    void finish(const GuestMemory& mem) {
        collecting = false;
        if (pending.faces.empty()) return;
        // Preserve the exact low-resolution result to identify the buffer
        // the Copper is actually showing, independently of host refresh.
        pending.indices.resize(320*184);
        u32 base = mem.peek32(0x100a);
        // Four separate 8,000-byte bitplanes, eight pixels per byte.
        for (u32 group=0; group<40*184; ++group) {
            u8 planes[4];
            for (int n=0; n<4; ++n) planes[n] = mem.peek8(base+group+8000*n);
            for (int bit=0; bit<8; ++bit) {
                u8 index = 0;
                for (int n=0; n<4; ++n) index |= ((planes[n] >> (7-bit)) & 1) << n;
                pending.indices[group*8+bit] = index;
            }
        }
        pending.serial = latest.serial+1;
        std::swap(previous, latest);
        std::swap(pending, latest);
    }

    void observe(u32 pc, const M68kState& cpu, const GuestMemory& mem) {
        if (!enabled) {
            collecting = false;
            distant.clear();
            slots.clear();
            return;
        }
        if (pc==0x6249a) { distant.clear(); slots.clear(); seen.fill(false); return; }
        if(pc==0x624de){
            const u32 i=(cpu.a[6]-0xbd04)/20;
            if(i<128){before[i]=position(mem,cpu.a[6]); seen[i]=true;}
            return;
        }
        if(pc==0x62c04){
            if(directFlight && distance)captureCraft(cpu,mem,true);
            return;
        }
        if(pc==0x60a1c){traces.clear();return;}
        if(pc==0x60a48){
            auto& d=cpu.d;
            particle.plume=surround && mem.peek32(cpu.a[6])==0x60d22;
            particle.travel={float(s16(d[3])),float(s16(d[4])),float(s16(d[5]))};
            particle.end={float(s16(d[0])),float(s16(d[1])),float(s16(d[2]))};
            return;
        }
        if(pc==0x60aa4 || pc==0x60b12 || pc==0x60b48){
            Trace t=particle;
            t.end.x+=t.travel.x;
            t.end.y+=t.travel.y;
            t.end.z+=t.travel.z;
            if(pc==0x60b12){
                t.end.y=s16(mem.peek16(0x1080))+(s16(cpu.d[1])-70)*s16(cpu.d[2])/256.f;
                t.travel.y=0;
            }
            traces[cpu.a[4]+4]=t;
            return;
        }
        if (pc==0x62508 && distance) { captureCraft(cpu,mem); return; }
        if (pc==0x625b0) { slots[cpu.a[1]]=cpu.a[6]; return; }
        if (pc == 0x65174 || pc == 0x65da0) {
            pending.travel.fill({});
            pending.contactCount=0;
            if(pc==0x65174){
                for(unsigned i=0;i<std::min<unsigned>(128,mem.peek16(0xc9ee));++i){
                    if(combatMotion){
                        auto& contact=pending.contacts[i];
                        const u32 slot=0xbd04+i*20;
                        for(unsigned j=0;j<6;++j)contact.state[j]=s16(mem.peek16(slot+2*j));
                        contact.callback=mem.peek32(slot+16);
                        pending.contactCount=i+1;
                    }
                    if(!seen[i])continue;
                    auto v=difference(position(mem,0xbd04+i*20),before[i]);
                    if(std::max({std::abs(v.x),std::abs(v.y),std::abs(v.z)})<1024)
                        pending.travel[i]=v;
                }
            }
            pending.hullY=word(mem.peek16(0x106e));
            pending.title = pc == 0x65da0;
            pending.faces.clear();
            pending.starts.clear();
            pending.positions.clear();
            actor=0;
            for (int i=0;i<3;++i) pending.eye[i]=mem.peek16(0x107e + 2*i);
            std::sort(distant.begin(),distant.end(),[](const Craft& a,const Craft& b) {
                return a.origin.z<b.origin.z;
            });
            vertices.clear();
            queue.clear();
            collecting = true;
            return;
        }
        if (!collecting) return;
        const auto& a = cpu.a;
        const auto& d = cpu.d;
        auto at = [&](u32 address, int i) {
            auto v = vertices.find(address);
            if (v != vertices.end()) return v->second;
            return screen(word(d[i]), word(d[i+1]));
        };
        switch (pc) {
        case 0x673aa: {
            auto found=slots.find(a[5]-4);
            actor=found==slots.end() ? 0 : found->second;
            return;
        }
        case 0x67442:
            if (a[6]==0x4b638) actor=1; // player
            return;
        case 0x6735a: case 0x67400: actor=0; return;
        case 0x6554e:
            if (distance) {
                const int eyeRow = mem.peek16(0x1082)/256 - 14;
                terrainRows(mem,eyeRow+9,eyeRow-(surround?horizon:0));
            }
            finish(mem);
            return;
        case 0x65da6: finish(mem); return;
        // EXT.L immediately before perspective division. Terrain stores
        // predecrement A6, models store to A5 and shadows to A5+4.
        case 0x65204: case 0x652b4: case 0x6534c: case 0x653c8: case 0x6544c:
        case 0x674c6: case 0x6751a: case 0x6769a: case 0x676e2: case 0x677fe: {
            const u32 dest = pc < 0x66000 ? a[6]-4 : a[5]+((pc==0x6751a || pc==0x676e2) ? 4 : 0);
            vertices[dest] = {float(word(d[0])),float(word(d[1])),float(word(d[2]))};
            return;
        }
        case 0x654b2: {
            if (distance) {
                // A6 advances four bytes per column, 52 per grid row.
                const u32 offset = a[6]-0x1304;
                if (offset%52==0 && offset<11*52) {
                    const int eyeRow = mem.peek16(0x1082)/256 - 14;
                    const int row = eyeRow+20-int(offset/52);
                    terrainRows(mem,offset==0 ? eyeRow+(surround?horizon:distance) : row,row-1);
                }
                return;
            }
            Face f;
            f.count = 4;
            f.ink = a[0] & 31;
            f.v[0] = at(a[6],0);
            f.v[1] = at(a[6]+4,2);
            f.v[2] = at(a[6]+56,6);
            f.v[3] = at(a[6]+52,4);
            pending.faces.push_back(f);
            return;
        }
        // Face records contain three vertex pointers. The ship can defer
        // drawing its faces into the 14-byte records consumed at 0x6765a.
        case 0x6761c: case 0x675fa: case 0x6773c: case 0x67758: case 0x678d2: {
            Face f;
            const bool shadow = pc==0x675fa || pc==0x6773c;
            for (int i=0; i<3; ++i)
                f.v[i] = at(mem.peek32(a[6]+4*i)+(shadow ? 4 : 0),2*i);
            if (!shadow) f.record=a[6];
            if (pc==0x6761c || pc==0x675fa)
                track(f,actor,a[4],a[6],mem,shadow);
            // In stereo use the same closed mesh across the old near
            // box boundary. Do not also draw the original partial hull.
            f.replaced=surround && distance && pc==0x6761c && actor>=0xbd04+20;
            if (pc==0x6761c) queue[a[5]] = f;
            else {
                f.ink = a[0]&31;
                pending.faces.push_back(f);
            }
            return;
        }
        case 0x6765a: {
            Face f;
            auto saved = queue.find(a[6]-14);
            if (saved!=queue.end()) f = saved->second;
            else for (int i=0; i<3; ++i) f.v[i] = screen(word(d[2*i]),word(d[2*i+1]));
            f.ink = a[0]&31;
            pending.faces.push_back(f);
            return;
        }
        case 0x63a34: case 0x63a6a: case 0x63aa0: case 0x63ad0: {
            Face f;
            f.count = 4;
            f.ink = a[0]&31;
            // Quad input is two endpoint pairs, not perimeter order.
            for (int i=0; i<4; ++i) f.v[i] = screen(word(d[2*i]),word(d[2*i+1]));
            std::swap(f.v[2], f.v[3]);
            pending.faces.push_back(f);
            return;
        }
        // Small point effects use bit masks. Read their colours after
        // the guest has applied the mask, before the next depth bucket.
        case 0x654fa: case 0x65544:
            dot_mask = 0;
            if (a[0]>=0x5788a && a[0]<=0x57c9a) {
                dot={};
                if(auto it=traces.find(a[5]); it!=traces.end()){
                    dot=it->second;
                    dot.end=difference(dot.end,position(mem,0x107e));
                    dot.end.z+=3584;
                }
                dot_x = mem.peek16(a[5]);
                dot_y = mem.peek16(a[5]+2);
                dot_height = a[0]==0x5788a || mem.peek8(0x57888) ? 1 : 2;
                if (dot_x<320 && dot_y<(a[0]==0x5788a ? 184 : 183))
                    dot_mask = mem.peek16(a[3]+2*(dot_x&15));
            }
            return;
        case 0x654fc: case 0x65546:
            if (dot_mask) {
                for (int y=dot_y; y<std::min(dot_y+dot_height,184); ++y)
                    for (int bit=0; bit<16; ++bit) if (dot_mask & (0x8000>>bit)) {
                        const int x = (dot_x&~15)+bit;
                        Face f;
                        f.count = 1;
                        f.plume=dot.plume;
                        f.v[1]=dot.end;
                        f.v[2]=dot.travel;
                        f.ink = pixel(mem,mem.peek32(0x100a),x,y);
                        f.v[0] = screen(x,y);
                        pending.faces.push_back(f);
                    }
                dot_mask = 0;
            }
            return;
        }
    }

    using Palette = std::array<u32,24>;
    void draw(const Face& face, const Palette& palette) {
        if (face.ink >= palette.size()) return;
        const int w = output.width, h = output.height;
        const float sx = w/320.f, sy = h/200.f;
        float x[4], y[4], low = float(h), high = 0;
        for (unsigned i=0; i<face.count; ++i) {
            auto v = face.v[i];
            if (v.z <= 0) return;
            x[i] = (160.f + 256.f*v.x/v.z)*sx;
            y[i] = (86.f + 256.f*v.y/v.z)*sy;
            low = std::min(low,y[i]);
            high = std::max(high,y[i]);
        }
        auto boundary = [](float coordinate,int limit) {
            return int(std::clamp(std::ceil(coordinate-0.5f),0.f,float(limit)));
        };
        const u32 colour = palette[face.ink];
        if (face.count==1) {
            for (int row=boundary(y[0],h); row<boundary(y[0]+sy,h); ++row)
                std::fill(output.line(row)+boundary(x[0],w),output.line(row)+boundary(x[0]+sx,w),colour);
            return;
        }
        for (int row=boundary(low,h), stop=boundary(high,h); row<stop; ++row) {
            int cuts[4], n=0;
            const float center = row+0.5f;
            for (unsigned i=0,j=face.count-1; i<face.count; j=i++) {
                if ((y[i]>center)==(y[j]>center)) continue;
                const float t = (center-y[j])/(y[i]-y[j]);
                cuts[n++] = boundary(x[j]+t*(x[i]-x[j]),w);
            }
            std::sort(cuts,cuts+n);
            for (int i=1; i<n; i+=2)
                std::fill(output.line(row)+cuts[i-1],output.line(row)+cuts[i],colour);
        }
    }

public:
    bool enabled = false;
    bool smooth = true;
    // Optional consumer for the modern 3D view. The normal SDL builds
    // leave this empty. Coordinates use the original camera space.
    std::function<void(float,float,float,unsigned,u32,bool)> emitVertex;
    std::function<bool(u32,const Vertex*,u32)> replaceModelFace;
    std::array<float,3> viewOrigin{};
    std::function<void(float,float,u32,Vertex,Vertex,bool)> emitPoint;
    std::array<float,3> faceTravel{};
    std::array<std::array<float,3>,128> contactTravel{};
    u32 displayFrame=0;
    std::array<Contact,128> contacts{};
    unsigned contactCount=0;
    bool combatMotion=false;
    u64 displaySerial=0;
    float displayFraction = 0; // Between PAL ticks, presentation only.
    bool directFlight=false;
    int hullY=0;
    bool playerFace=false;
    u64 newestScene() const {return latest.serial;}
    std::function<u64()> frameCounter;
    bool worldVisible = false;
    unsigned distantFaces = 0;
    unsigned intermediateFrames = 0;
    // The seated viewer can look away from the original forward frustum.
    // Only capture extra geometry. Never change the guest's visibility tests.
    bool surround=false;
    static constexpr int horizon=52;
    int distance = 76; // tiles from the camera, zero retains the Amiga patch

    void install(Runtime& runtime) {
        if(combatMotion){
            for(u32 pc:{0x624de,0x62c04,0x60a1c,0x60a48,0x60aa4,0x60b12,0x60b48})
                runtime.hooks().add(pc,HookMode::Before,"combat_motion",
                    [this,pc](M68kState& state,Runtime& rt)->u32{
                        observe(pc,state,rt.memory());
                        return pc;
                    });
        }
        for (u32 pc : {0x6249a,0x62508,0x625b0,0x673aa,0x67442,0x6735a,0x67400,0x65174,0x6554e,0x65da0,0x65da6,0x65204,0x652b4,0x6534c,0x653c8,0x6544c,
                       0x674c6,0x6751a,0x6769a,0x676e2,0x677fe,0x654b2,0x6761c,0x675fa,
                       0x6773c,0x67758,0x678d2,0x6765a,0x63a34,0x63a6a,0x63aa0,0x63ad0,
                       0x654fa,0x65544,0x654fc,0x65546}) {
            runtime.hooks().add(pc, HookMode::Before, "scene_capture",
                [this,pc](M68kState& state, Runtime& rt) -> u32 {
                    if (pc==0x6554e || pc==0x65da6)
                        pending.frame=frameCounter?frameCounter():state.cycles/(2*kColourClocksPerLinePal*kLinesPerFramePal);
                    observe(pc,state,rt.memory());
                    return pc;
                });
        }
    }

    const Framebuffer& render(const Framebuffer& src, const Chipset& chip, int w, int h) {
        worldVisible = false;
        if (!enabled || !latest.serial || src.width!=640 || src.height!=200 ||
            w<=0 || h<=0 || w>8192 || h>8192) return src;
        Palette palette{};
        for (unsigned i=0; i<16; ++i) {
            u32 c = chip.peek_register(0x180+2*i);
            palette[i] = 0xff000000u | (((c>>8)&15)*17<<16) | (((c>>4)&15)*17<<8) | (c&15)*17;
        }
        // The eight extra span programs dither the high bitplane.
        for (int i=0;i<8;++i)
            palette[16+i] = 0xff000000u | (((palette[i]&0xfefefe)+(palette[i+8]&0xfefefe))>>1);
        const Scene* scene = nullptr;
        // The game renders ahead of the beam. Select the nearest completed
        // page by sampling its displayed colours. Reject unrelated screens.
        int best = 160;
        for (auto* candidate : {&latest,&previous}) if (candidate->serial) {
            int misses = 0;
            for (int y=5;y<184;y+=3)
                for (int x=1;x<320;x+=3)
                    misses += palette[candidate->indices[y*320+x]] != src.pixels[(y+16)*640+x*2];
            if (misses < best) { best = misses; scene = candidate; }
        }
        if (!scene) return src;
        // Use the newest complete geometry and the displayed page for
        // overlays. Advance only on PAL refreshes, never on a resize.
        const Scene* geometry=scene;
        float phase=1.f;
        Vertex delta{};
        if (smooth && distance && !latest.title && !previous.title && previous.serial &&
            latest.frame>previous.frame && latest.frame-previous.frame<=10) {
            geometry=&latest;
            const u64 ticks=latest.frame-previous.frame;
            const auto now=chip.frames_completed();
            if (now>=latest.frame)
                phase=std::min(1.f,(float(now-latest.frame)+displayFraction)/float(ticks));
            auto shift=[&](int i){return float(word(latest.eye[i]-previous.eye[i]));};
            delta={shift(0),shift(1),shift(2)};
            if (std::max({std::abs(delta.x),std::abs(delta.y),std::abs(delta.z)})>1024) phase=1.f;
        }
        if(directFlight && !latest.title && !scene->title){geometry=&latest;phase=1;}
        worldVisible = bool(emitVertex) && !geometry->title;
        if (worldVisible) {
            hullY=geometry->hullY;
            // A scene finished inside PAL tick n first becomes available
            // at boundary n+1. Start interpolation at that boundary.
            displayFrame=u32(geometry->frame)+1;
            contactCount=geometry->contactCount;
            std::copy_n(geometry->contacts.begin(),contactCount,contacts.begin());
            for(unsigned i=0;i<128;++i){
                auto v=geometry->travel[i];
                contactTravel[i]={v.x,v.y,v.z};
            }
            displaySerial=geometry->serial;
            viewOrigin={geometry->eye[0]-delta.x*(1-phase),
                        word(geometry->eye[1])-delta.y*(1-phase),
                        geometry->eye[2]-14*256-delta.z*(1-phase)};
        }
        if (!worldVisible && lastPhase==phase && last_serial==geometry->serial && int(output.width)==w && int(output.height)==h &&
            last_frame==src.pixels) return output;
        lastPhase=phase;
        last_serial=geometry->serial;
        if (phase>0 && phase<1) ++intermediateFrames;
        last_frame = src.pixels;
        output.width=w;
        output.height=h;
        output.pixels.assign(std::size_t(w)*h,worldVisible ? 0u : palette[0]);
        auto submit = [&](const Face& f) {
            if (worldVisible && f.replaced) return;
            if (worldVisible && f.count==1 && emitPoint && f.ink<palette.size()) {
                emitPoint(f.v[0].x+160,f.v[0].y+86,palette[f.ink],f.v[1],f.v[2],f.plume);
                return;
            }
            if (!worldVisible || f.count==1) { draw(f,palette); return; }
            if (f.ink>=palette.size()) return;
            auto v=f.count==3 ? f.v[3] : Vertex{};
            faceTravel={v.x/256.f,-v.y/256.f,-v.z/256.f};
            playerFace=f.record>=0x4b67c && f.record<=0x4b72c;
            if (f.record && replaceModelFace && replaceModelFace(f.record,f.v,palette[f.ink])) return;
            if (f.ink==0 && f.count==3) return;
            auto emit=[&](int index) {
                auto p=f.v[index];
                emitVertex(p.x,p.y,p.z,f.ink,palette[f.ink],f.count==4);
            };
            emit(0); emit(1); emit(2);
            if (f.count==4) { emit(0); emit(2); emit(3); }
        };
        distantFaces=0;
        for (const auto& face : geometry->faces) {
            if (face.distant) ++distantFaces;
            if (phase==1 || face.motion<0 || face.count==1) {
                submit(face);
                continue;
            }
            Face blended=face;
            for (unsigned i=0;i<face.count;++i) {
                auto& v=blended.v[i];
                Vertex step=delta;
                if (face.motion>0) {
                    const auto old=geometry->starts[face.motion-1][i];
                    step={old.x-v.x,old.y-v.y,old.z-v.z};
                }
                v.x+=step.x*(1-phase);
                v.y+=step.y*(1-phase);
                v.z+=step.z*(1-phase);
            }
            submit(blended);
        }
        // Test the overlay at guest resolution, then expand only the
        // occupied pixels. Pixel centres match nearest-neighbour sampling.
        auto edge=[](int i,int size,int source) {
            return (2*i*size+source-1)/(2*source);
        };
        for (int j=0;j<200;++j) {
            int top=edge(j,h,200), bottom=edge(j+1,h,200);
            for (int i=0;i<320;++i) {
                const auto colour=src.pixels[j*640+i*2];
                const bool overlay=scene->title ? (j<16 || j>=144 || i<80 || i>=240)
                                                : (j<20 || (i<64 && j<64));
                if (worldVisible && overlay) continue;
                if (!overlay && colour==palette[scene->indices[(j-16)*320+i]]) continue;
                const int left=edge(i,w,320),right=edge(i+1,w,320);
                for (int y=top;y<bottom;++y)
                    std::fill(output.line(y)+left,output.line(y)+right,colour);
            }
        }
        return output;
    }
};
} // namespace arecomp
