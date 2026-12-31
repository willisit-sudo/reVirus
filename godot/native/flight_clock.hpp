#pragma once
#include "lander.hpp"

// A display tick is still exactly one PAL period. During Modern flight
// allow extra CPU instructions per chipset clock and pace the game loop
// separately. All audio DMA, input sampling and interrupts stay on PAL time.
class FlightClock final : public HardwareModel {
    static constexpr u64 period=2*kColourClocksPerLinePal*kLinesPerFramePal;
    static constexpr u32 flightLoop=0x64204, crashLoop=0x66c72;
    Chipset* chip=nullptr;
    u64 cpuBase=0, palBase=0, deadline=0, nextFlight=0;
    u32 multiplier=1;
    bool modern=false;
    u32 held=0, pressed=0;
    unsigned launches=0;
    bool missileDown=false;
    bool canLaunch(const GuestMemory& m) const {
        return active() && !m.peek8(0x3ca07) && !m.peek8(0x3ca09) &&
            !m.peek8(0x3ca0b) && m.peek8(0x3ca10);
    }

    u64 pal(u64 cycles) const {return palBase+(cycles-cpuBase)/multiplier;}
    u64 host(u64 ticks) const {return cpuBase+(ticks-palBase)*multiplier;}
    void run_until(MasterTick t) override {chip->run_until(pal(t));}
    MasterTick next_event_time() const override {return host(chip->next_event_time());}
    u8 pending_interrupt_level() const override {return chip->pending_interrupt_level();}
    u32 acknowledge_interrupt(u8 level) override {return chip->acknowledge_interrupt(level);}

    u32 flight(M68kState& cpu,Runtime& rt,u32 loop){
        if(modern){
            const u64 now=pal(cpu.cycles);
            if(now<nextFlight){
                // Idle at a safe instruction boundary, servicing hardware
                // interrupts instead of advancing any game state.
                const u64 end=std::min({nextFlight,deadline,now+1024});
                rt.advance_cpu_cycles(cpu,u32(host(end)-cpu.cycles));
                return rt.interrupt_should_preempt(cpu)?rt.enter_pending_interrupt(cpu,loop):loop;
            }
            // Align to the same beam phase and leave room for the mouse IRQ.
            nextFlight=(now/period+6)*period+period/8;
            if(std::getenv("VIRUS_PROFILE"))
                std::fprintf(stderr,"%s %llu %u %u\n",loop==flightLoop?"flight":"crash",
                    (unsigned long long)(now/period),u32(now%period),rt.memory().peek16(0xc9ec));
        }
        return rt.blocks().find(loop)(cpu,rt);
    }
public:
    Lander lander;
    u64 ticks() const {return deadline/period;}
    int sampleX=0,sampleY=0;
    u64 controls=0;
    std::array<s16,9> orientation{};
    bool hasSample=false;
    std::array<int,2> mouse(Runtime& rt) const {
        const u16 counters=rt.read16(0xdff00a);
        const u16 sampled=rt.memory().peek16(0x606b4);
        return {s16(rt.memory().peek16(0x609f4)+s8((counters&255)-(sampled&255))),
                s16(rt.memory().peek16(0x609f6)+s8((counters>>8)-(sampled>>8)))};
    }
    void key(const GuestMemory& m,int event){
        // The original binding is a pointer into the raw-key table.
        if(m.peek32(0x6064e)!=0x60962u+u32(event&127))return;
        if(event<128 && !missileDown && canLaunch(m))
            launches=std::min(launches+1,unsigned(m.peek16(0xc9f0)));
        missileDown=event<128;
    }
    void install(Runtime& rt,Chipset* hw){
        chip=hw;
        rt.set_hardware(this);
        for(u32 loop:{flightLoop,crashLoop}){
            rt.hooks().add(loop,HookMode::Replace,"modern_flight_clock",
                [this,loop](M68kState& cpu,Runtime& rt){return flight(cpu,rt,loop);});
        }
        // 66610 is the mouse branch of flight control, after the game
        // reads its VBlank sample and before it computes the bank angle.
        rt.hooks().add(0x66610,HookMode::Before,"latest_mouse",
            [this](M68kState& cpu,Runtime& rt)->u32{
                if(active()){
                    auto aim=mouse(rt);
                    cpu.d[0]=sampleX=aim[0];
                    cpu.d[1]=sampleY=aim[1];
                    hasSample=true;
                    const u32 buttons=held|pressed;
                    cpu.d[2]=(cpu.d[2]&~3u)|((buttons&1)<<1)|((buttons&2)>>1);
                    pressed=0;
                }
                return 0x66610;
            });
        // 1084 is shared with other models. Capture the lander before
        // enemy updates can reuse the matrix in the same PAL tick.
        rt.hooks().add(0x667b6,HookMode::Before,"lander_matrix",
            [this](M68kState&,Runtime& rt)->u32{
                if(active() && hasSample){
                    for(int i=0;i<9;++i)orientation[i]=s16(rt.memory().peek16(0x1084+2*i));
                    ++controls;
                }
                return 0x667b6;
            });
        rt.hooks().add(0x66936,HookMode::Replace,"modern_lander",
            [this](M68kState& cpu,Runtime& rt){
                if(active())return lander.begin(cpu,rt,ticks()-1);
                return rt.blocks().find(0x66936)(cpu,rt);
            });
        // $668fe tests the keyboard once per game update. A complete
        // tap can fall between samples. Consume at most one down edge,
        // retaining the game's ammunition, targeting and held-key latch.
        rt.hooks().add(0x668fe,HookMode::Replace,"modern_missile_tap",
            [this](M68kState& cpu,Runtime& rt)->u32{
                if(launches && canLaunch(rt.memory())){
                    --launches;
                    return 0x6690a;
                }
                return rt.blocks().find(0x668fe)(cpu,rt);
            });
        // The display waits for an interrupt to complete the buffer clear.
        // Avoid spending the faster CPU budget polling an unchanged flag.
        for(u32 pc:{0x6547eu,0x58cfeu,0x67822u}){
            rt.hooks().add(pc,HookMode::Replace,"modern_blitter_wait",
                [this,pc](M68kState& cpu,Runtime& rt){
                    if(multiplier>1 && rt.memory().peek16(0x606ac)){
                        rt.advance_cpu_cycles(cpu,u32(std::min<u64>(1024,host(deadline)-cpu.cycles)));
                        return rt.interrupt_should_preempt(cpu)?rt.enter_pending_interrupt(cpu,pc):pc;
                    }
                    return rt.blocks().find(pc)(cpu,rt);
                });
        }
    }
    bool active() const {return modern && nextFlight!=0;}
    void tick(Runtime& rt,M68kState& cpu,bool enabled,u32 buttons){
        const u32 down=buttons&3;
        if(enabled && active() && !rt.memory().peek8(0x3ca0b))
            pressed|=(down&~held)|((buttons>>2)&3);
        else pressed=0;
        held=down;
        modern=enabled;
        if(!enabled || deadline>nextFlight+period) nextFlight=0;
        if(!canLaunch(rt.memory()))launches=0;
        if(!nextFlight){hasSample=false;lander.running=false;}
        u32 speed=nextFlight?3:1;
        if(speed!=multiplier){
            // Change rate on the last exact PAL boundary, preserving the
            // instruction overshoot from Runtime::run.
            const auto boundary=host(deadline);
            cpuBase=boundary;
            palBase=deadline;
            multiplier=speed;
        }
        deadline+=period;
        u64 end=host(deadline);
        if(end>cpu.cycles) rt.run(cpu,end-cpu.cycles);
        lander.sync(rt,ticks());
    }
};
