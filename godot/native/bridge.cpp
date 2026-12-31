// Godot 4.5 GDExtension, single local game. Separate main-thread simulation and presentation calls.
#include <gdextension_interface.h>
#include <cstdio>
#include <cstring>
#include <memory>
#include <stdexcept>
#include "blocks.hpp"
#include "port.hpp"
#include "scene.hpp"

using namespace arecomp;
#include "models.hpp"
#include "flight_clock.hpp"
#include "steering.hpp"
namespace {
struct V3 { float x,y,z; };
struct RGBA { float r,g,b,a; };
struct Game {
    GuestMemory memory;
    Runtime runtime{memory, [] { RuntimeConfig c; c.log_unknown_targets=false; c.unknown_target=UnknownTargetPolicy::Fatal; return c; }()};
    M68kState cpu{};
    Chipset* chip;
    SceneRenderer scene;
    ModelLibrary models;
    std::vector<V3> positions, normals, effects, travel;
    std::vector<RGBA> colours;
    std::vector<float> samples;
    FlightClock clock;
    Steering steering;
    std::array<u8,256*256*4> terrain{};
    u32 mapFrame=0;
    void updateMap(u32 frame){
        if(mapFrame && frame-mapFrame<4) return;
        const auto flags=memory.peek32(0x1032), heights=memory.peek32(0x1036);
        if(flags>0x70000 || heights>0x70000) return;
        const auto* f=memory.host_ptr(flags);
        const auto* h=memory.host_ptr(heights);
        if(!f || !h)return;
        // $64cea clears all four planes of an 8x8 sector. $64acc
        // copies the 64x64 chart before plotting contacts on top.
        const auto* chart=memory.host_ptr(0x96a6);
        for(int i=0;i<65536;++i){
            terrain[4*i]=h[i];
            terrain[4*i+1]=(f[i]&32)?255:0;
            terrain[4*i+2]=f[i]&31;
            const unsigned x=((i+128)&255)>>2;
            const unsigned z=((128-(i>>8))&255)>>2;
            const auto* cell=chart+z*32+x/8;
            terrain[4*i+3]=((cell[0]|cell[8]|cell[16]|cell[24])&(128>>(x&7)))?255:0;
        }
        mapFrame=frame;
    }
    // Presentation follows the original screen transitions. Controls,
    // demo timeout and the bonus count-up remain in the game.
    std::array<int,7> panel{1};
    void panels(){
        for(u32 pc:{0x65ce4,0x65d36,0x65de8,0x65f1e,0x65e32,0x64126,
                    0x61f64,0x62010,0x62042,0x62098,0x620b6,
                    0x66cda,0x66d2c,0x66d64,0x66d6a,0x672cc,0x672f4,0x67020,0x670ce,0x671b0,0x671d6}){
            runtime.hooks().add(pc,HookMode::Before,"modern_panels",
                [this,pc](M68kState& c,Runtime&)->u32{
                    switch(pc){
                    case 0x65ce4: panel={1}; break;
                    case 0x65d36: panel={2}; break;
                    case 0x65e32: panel={3}; break;
                    // The last explosion displays GAME OVER before the
                    // separate full-screen wait. Space can skip that explosion.
                    case 0x66cda: case 0x66d2c:
                        if(panel[0]!=5)
                            panel={5,int(memory.peek16(0xca00))+1,int(memory.peek32(0x104a))};
                        break;
                    case 0x66d64: panel[5]=1; break;
                    case 0x66d6a: panel[5]=0; break;
                    // Preserve both competition numbers and expose the
                    // editor's active row and length (backspace leaves bytes).
                    case 0x672cc: panel[3]=int(c.d[0]); break;
                    case 0x672f4: panel[4]=int(c.d[0]); break;
                    case 0x67020: panel={6,-1,0,panel[3],panel[4]}; break;
                    case 0x670ce:
                        panel[1]=int((c.a[6]-0x66e32)/28);
                        panel[2]=u16(c.d[6]);
                        break;
                    case 0x671b0: panel[1]=-1; panel[5]=1; break;
                    case 0x61f64: panel={4,int(memory.peek16(0xca00))+1}; break;
                    case 0x62010: panel[2]=u16(c.d[6]); panel[3]=u16(c.d[0]); break;
                    case 0x62042: panel[4]=u16(c.d[7]); break;
                    case 0x62098: panel[5]=1; break;
                    default: panel={}; break;
                    }
                    return pc;
                });
        }
    }
    Game() {
        port::configure_memory(memory);
        if (!port::load_image(memory,"virus-payload.bin"))
            throw std::runtime_error("Cannot load virus-payload.bin in game folder");
        chip=port::configure_chipset(memory,runtime);
        generated::install_blocks(runtime.blocks());
        runtime.watch_translated_code();
        port::install_hooks(runtime);
        port::configure_cpu(cpu);
        clock.install(runtime,chip);
        panels();
        scene.combatMotion=true;
        scene.install(runtime);
        scene.enabled=true;
        scene.frameCounter=[this](){return chip->frames_completed();};
        scene.emitPoint=[this](float x,float y,u32 col,auto end,auto step,bool plume){
            if(y<20 || (x<64 && y<64))return;
            // Negative RGB identifies gravity particles from the lift jet.
            effects.push_back({x,y,float(col&0xffffff)*(plume?-1.f:1.f)});
            effects.push_back({end.x,end.y,end.z});
            effects.push_back({step.x,step.y,step.z});
        };
        scene.replaceModelFace=[this](u32 r,const auto* points,u32 rgb){
            auto emit=[this](P a,P b,P c,u32 col){
                for(P p:{a,b,c}) vertex(p.x,-p.y,p.z,0,col,false);
            };
            if(steering.draw(r,points,scene.hullY,memory,*chip,models,emit,clock,scene.surround))return true;
            return models.replace(memory,r,points,rgb,emit);
        };
        chip->set_audio_callback([this](s16 l,s16 r) {
            samples.push_back(l/32768.f);
            samples.push_back(r/32768.f);
        });
    }
    void vertex(float x,float y,float z,unsigned ink,u32 rgb,bool ground) {
        // Camera-relative geometry. One terrain cell spans one Godot unit.
        auto move=scene.faceTravel;
        travel.push_back({move[0],move[1],move[2]});
        positions.push_back({x/256.f,-y/256.f,-z/256.f});
        colours.push_back({float((rgb>>16)&255)/255,float((rgb>>8)&255)/255,
                           float(rgb&255)/255,ground ? (ink==8 ? 0.f : ink==7 ? .3f : ink>=9 && ink<=12 ? .5f : .7f) : (scene.playerFace?.84f:1.f)});
        size_t n=positions.size();
        if (n%3) return;
        auto a=positions[n-3], b=positions[n-2], c=positions[n-1];
        V3 u{b.x-a.x,b.y-a.y,b.z-a.z},v{c.x-a.x,c.y-a.y,c.z-a.z};
        V3 t{u.y*v.z-u.z*v.y,u.z*v.x-u.x*v.z,u.x*v.y-u.y*v.x};
        float len=std::sqrt(t.x*t.x+t.y*t.y+t.z*t.z);
        if (len<1e-8f) t={0,1,0};
        else {
            if (ground ? t.y<0 : t.x*a.x+t.y*a.y+t.z*a.z>0) len=-len;
            t={t.x/len,t.y/len,t.z/len};
        }
        normals.insert(normals.end(),3,t);
    }
    std::vector<u8> step(const std::vector<int>& input) {
        // mode, relative mouse, buttons, drawable size, then raw key events
        // 0..2 run a complete tick (including the single-step tests).
        // 3 samples the current pair of scenes, 4 clocks the game only.
        // Read only. $668c2 fires along the high bytes of column zero
        // and inherits the velocity after signed drag and engine impulse.
        if(input[0]==12){
            // Nozzle direction in guest space. Use the same rotation as the hull.
            const auto& m=steering.aim(clock);
            V3 axis{float(m[1]),float(m[4]),float(m[7])};
            std::vector<u8> result(sizeof(axis));
            std::memcpy(result.data(),&axis,sizeof(axis));
            return result;
        }
        if(input[0]==11){
            // Chosen at launch. The host never sends tracking poses to the game.
            scene.surround=input[1]!=0;
            return {u8(scene.surround)};
        }
        if(input[0]==8){
            panel[6]=int(memory.peek32(0x103e));
            std::vector<u8> result(sizeof(panel));
            std::memcpy(result.data(),panel.data(),sizeof(panel));
            return result;
        }
        if(input[0]==10){
            // Ten original entries: big-endian score, then 24 name bytes.
            const auto* table=memory.host_ptr(0x66e2e);
            return std::vector<u8>(table,table+10*28);
        }
        if(input[0]==9){
            // Original ship vertices and face indices for the title view.
            float mesh[54];
            for(int i=0;i<27;i++){
                mesh[i]=s16(memory.peek16(0x4b640+i*2));
                mesh[27+i]=(memory.peek32(0x4b67c+i/3*22+i%3*4)-0x1104)/8;
            }
            std::vector<u8> result(sizeof(mesh));
            std::memcpy(result.data(),mesh,sizeof(mesh));
            return result;
        }
        if(input[0]==7){
            const auto& m=steering.aim(clock);
            float shot[8]={};
            if(clock.active() && clock.hasSample && !memory.peek8(0x3ca0b) &&
               !memory.peek8(0x3ca09) && !memory.peek8(0x3ca07)){
                const bool thrust=(input[1]&1) && memory.peek16(0xc9de)>=3 &&
                                  s16(memory.peek16(0x1062))>=-0x3700;
                for(int i=0;i<3;++i){
                    int v=s16(memory.peek16(0x1066+2*i));
                    shot[i]=m[3*i]>>8;
                    shot[i+3]=v-(v>>6)-(thrust ? (m[3*i+1]>>11) : 0);
                }
                shot[6]=memory.peek16(0xc9ea);
                shot[7]=memory.peek16(0xc9de)>u16(thrust?3:0);
            }
            std::vector<u8> result(sizeof(shot));
            std::memcpy(result.data(),shot,sizeof(shot));
            return result;
        }
        if(input[0]==6){
            auto pose=clock.lander.view(memory,clock.ticks(),input[1]);
            std::vector<u8> result(sizeof(pose)+sizeof(float));
            std::memcpy(result.data(),pose.data(),sizeof(pose));
            float hull=scene.hullY;
            std::memcpy(result.data()+sizeof(pose),&hull,sizeof(hull));
            return result;
        }
        bool present=input[0]==3 || input[0]==5, simulate=input[0]==4;
        // Mode 5 may reuse a mesh already presented by this Godot view.
        bool bank=present && steering.sample(runtime,clock,scene.newestScene(),input[3],input[4]);
        if(input[0]==5 && !bank && clock.active() && scene.worldVisible &&
           scene.newestScene()==u32(input[2]) && !memory.peek8(0x3ca07)){
            const u32 same[]={0,0,0,0,u32(chip->frames_completed())};
            std::vector<u8> result(sizeof(same));
            std::memcpy(result.data(),same,sizeof(same));
            return result;
        }
        int mode=present?2:input[0];
        scene.displayFraction=present?std::clamp(input[1],0,999999)/1000000.f:0.f;
        samples.clear();
        if(!present){
            for (size_t i=6;i<input.size();++i){
                clock.key(memory,input[i]);
                chip->set_key(input[i]&127,input[i]<128);
            }
            chip->set_mouse(input[1],input[2],input[3]&1,input[3]&2);
            scene.directFlight=mode==2 || simulate;
            clock.tick(runtime,cpu,mode==2 || simulate,input[3]);
        }
        if(simulate){
            const u32 header[]={0,0,u32(samples.size()/2),0,u32(chip->frames_completed())};
            std::vector<u8> result(sizeof(header)+4*samples.size());
            std::memcpy(result.data(),header,sizeof(header));
            if(!samples.empty()) std::memcpy(result.data()+sizeof(header),samples.data(),samples.size()*4);
            return result;
        }
        const auto& src=chip->framebuffer();
        effects.clear(); travel.clear(); positions.clear(); normals.clear(); colours.clear();
        if(mode==2) models.begin(memory);
        scene.directFlight=mode==2;
        scene.emitVertex=nullptr;
        if (mode==2) scene.emitVertex=[this](auto... args){vertex(args...);};
        int w=mode==1 ? std::clamp(input[4],320,4096) : 320;
        int h=mode==1 ? std::clamp(input[5],200,2400) : 200;
        const auto& pixels=mode==0 ? src : scene.render(src,*chip,w,h);
        // Header (five little endian u32s), stereo floats, RGBA8, then
        // independent position, normal and colour arrays for ArrayMesh.
        const u32 header[]={pixels.width,pixels.height,u32(samples.size()/2),
                            u32(positions.size()),u32(chip->frames_completed())};
        std::vector<u8> packet;
        packet.reserve(264000+sizeof(header)+samples.size()*4+pixels.pixels.size()*4+positions.size()*52);
        auto append=[&](const void* data,size_t bytes) {
            if (!bytes) return;
            auto p=static_cast<const u8*>(data);
            packet.insert(packet.end(),p,p+bytes);
        };
        append(header,sizeof(header));
        append(samples.data(),samples.size()*4);
        for (u32 p:pixels.pixels) {
            const u32 rgba=(p&0xff00ff00u)|((p&255)<<16)|((p>>16)&255);
            append(&rgba,4);
        }
        append(positions.data(),positions.size()*sizeof(V3));
        append(normals.data(),normals.size()*sizeof(V3));
        append(colours.data(),colours.size()*sizeof(RGBA));
        if(!positions.empty()){
            append(scene.viewOrigin.data(),12);
            // HUD counters mirror the routines at 659c4 and 65a70.
            updateMap(header[4]);
            u32 count=scene.contactCount;
            const u32 hud[]={memory.peek32(0x103e),memory.peek32(0x104a),
                u32(memory.peek16(0xca00))+1,u32(std::max(0,int(memory.peek16(0xca02))-1)),
                memory.peek16(0xc9f0),mapFrame,count,u32(scene.displaySerial),memory.peek16(0xc9de)};
            append(hud,sizeof(hud));
            append(terrain.data(),terrain.size());
            for(u32 i=0;i<count;i++){
                const auto& state=scene.contacts[i].state;
                // Group updates of the same craft together as its AI changes
                // state. $663f0 skips waiting entries and our own missile.
                u32 pc=scene.contacts[i].callback;
                int kind=pc==0x637fc ? 8 : pc==0x636b8 ? 7 :
                         pc>=0x635a6 ? 6 : pc>=0x633a4 ? 5 : pc>=0x631fa ? 4 :
                         pc>=0x62f2a ? 3 : pc>=0x62b60 ? 2 : pc>=0x62a00 ? 1 : 0;
                // Waiting is a callback, not a height. Active ships
                // can remain at or pass through the spawn altitude.
                if(state[1]==-3840 && pc!=0x62694 && pc!=0x62a00 && pc!=0x62b60 &&
                   pc!=0x62f2a && pc!=0x631fa && pc!=0x633a4 && pc!=0x635a6)
                    kind|=0x10;
                float contact[]={float(u16(state[0])),float(state[1]),float(u16(state[2])),
                    float(state[3]),float(state[4]),float(state[5]),float(kind)};
                append(contact,sizeof(contact));
            }
            append(&scene.displayFrame,4);
            append(scene.contactTravel.data(),12*count);
            append(travel.data(),travel.size()*sizeof(V3));
            append(effects.data(),effects.size()*sizeof(V3));
        }
        return packet;
    }
};

std::unique_ptr<Game> game;
GDExtensionInterfaceGetProcAddress api;
GDExtensionClassLibraryPtr lib;
#define GD(type,name) reinterpret_cast<GDExtensionInterface##type>(api(name))
constexpr auto bytesType=GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY;
constexpr auto nameType=GDEXTENSION_VARIANT_TYPE_STRING_NAME;
struct Name {
    alignas(8) u8 data[8]{};
    explicit Name(const char* text) { GD(StringNameNewWithUtf8Chars,"string_name_new_with_utf8_chars")(data,text); }
    ~Name(){ GD(VariantGetPtrDestructor,"variant_get_ptr_destructor")(nameType)(data); }
};
void call(void*,GDExtensionClassInstancePtr,const GDExtensionConstVariantPtr* args,
          GDExtensionInt count,GDExtensionVariantPtr result,GDExtensionCallError* err) {
    *err={};
    std::vector<u8> packet;
    try {
        if (count<6 || count>512) throw std::runtime_error("Invalid input count");
        std::vector<int> inputs;
        auto getInt=GD(GetVariantToTypeConstructor,"get_variant_to_type_constructor")(GDEXTENSION_VARIANT_TYPE_INT);
        for (int i=0;i<count;++i) {
            if (GD(VariantGetType,"variant_get_type")(args[i])!=GDEXTENSION_VARIANT_TYPE_INT)
                throw std::runtime_error("Integer input expected");
            int64_t value=0;
            getInt(&value,const_cast<void*>(args[i]));
            inputs.push_back(int(value));
        }
        if (!game) game=std::make_unique<Game>();
        packet=game->step(inputs);
    } catch (const FatalError& e) {
        std::fprintf(stderr,"reVirus: %s at %08x\n",e.reason,e.address);
    } catch (const std::exception& e) { std::fprintf(stderr,"reVirus: %s\n",e.what()); }
    alignas(8) u8 buffer[16]{};
    GD(VariantGetPtrConstructor,"variant_get_ptr_constructor")(bytesType,0)(buffer,nullptr);
    if (!packet.empty()) {
        Name resize("resize");
        const int64_t length=packet.size();
        const void* values[]={&length};
        int64_t status=0;
        GD(VariantGetPtrBuiltinMethod,"variant_get_ptr_builtin_method")(bytesType,resize.data,848867239)(buffer,values,&status,1);
        if (!status) std::memcpy(GD(PackedByteArrayOperatorIndex,"packed_byte_array_operator_index")(buffer,0),packet.data(),packet.size());
    }
    GD(GetVariantFromTypeConstructor,"get_variant_from_type_constructor")(bytesType)(result,buffer);
    GD(VariantGetPtrDestructor,"variant_get_ptr_destructor")(bytesType)(buffer);
}
void initialize(void*,GDExtensionInitializationLevel level) {
    if (level!=GDEXTENSION_INITIALIZATION_SCENE) return;
    Name type("VirusCore"), parent("Object"), method("step"), empty("");
    GDExtensionClassCreationInfo5 info{};
    info.is_abstract=true;
    info.is_exposed=true;
    GD(ClassdbRegisterExtensionClass5,"classdb_register_extension_class5")(lib,type.data,parent.data,&info);
    alignas(8) u8 hint[8]{};
    GD(StringNewWithUtf8Chars,"string_new_with_utf8_chars")(hint,"");
    GDExtensionPropertyInfo ret{bytesType,empty.data,empty.data,0,hint,6};
    GDExtensionClassMethodInfo m{};
    m.name=method.data;
    m.method_flags=GDEXTENSION_METHOD_FLAG_NORMAL|GDEXTENSION_METHOD_FLAG_STATIC|GDEXTENSION_METHOD_FLAG_VARARG;
    m.call_func=call;
    m.has_return_value=true;
    m.return_value_info=&ret;
    GD(ClassdbRegisterExtensionClassMethod,"classdb_register_extension_class_method")(lib,type.data,&m);
    GD(VariantGetPtrDestructor,"variant_get_ptr_destructor")(GDEXTENSION_VARIANT_TYPE_STRING)(hint);
}
void terminate(void*,GDExtensionInitializationLevel level) {
    if (level!=GDEXTENSION_INITIALIZATION_SCENE) return;
    game.reset();
    Name type("VirusCore");
    GD(ClassdbUnregisterExtensionClass,"classdb_unregister_extension_class")(lib,type.data);
}
}
#ifdef _WIN32
#define EXPORT __declspec(dllexport)
#else
#define EXPORT __attribute__((visibility("default")))
#endif
extern "C" EXPORT GDExtensionBool virus_init(GDExtensionInterfaceGetProcAddress get,
        GDExtensionClassLibraryPtr library,GDExtensionInitialization* init) {
    api=get; lib=library;
    init->minimum_initialization_level=GDEXTENSION_INITIALIZATION_SCENE;
    init->initialize=initialize;
    init->deinitialize=terminate;
    return true;
}
