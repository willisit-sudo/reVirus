#pragma once
#include <cmath>

// Time in millionths of a 60 Hz step. Split steps at changes of the
// original force sample, never at render boundaries.
class Lander {
    static constexpr u64 step=1000000, pal=19968*60, interval=6*pal;
    struct Axis {
        double p=0,v=0,a=0,g=0;
        void integrate(double dt){
            // Virus applies thrust and signed drag before moving, gravity
            // afterwards. The half-step bias preserves both conventions:
            // at dt=1 displacement is v+a-g and final velocity is v+a.
            p+=dt*(v+.5*a*(1+dt)-g);
            v+=dt*a;
        }
    };
    std::array<Axis,3> axes{};
    u64 time=0,end=0;
    bool contact=false;

    // Height part of $656b2, including the flat base and water limit.
    static int floorY(const GuestMemory& m,int x,int z){
        if(u16(x)<0x900 && u16(z)<0x900)return 0x420;
        auto wave=[&](int n){return int(s16(m.peek16(0x4dbd0+((u16(n)>>5)&0x7fe))));};
        int h=wave(x-2*z)+wave(3*x+z)+wave(3*z-2*x)
            +(wave(4*x-5*z)>>1)+(wave(2*z-5*x)>>1)+(wave(6*x+5*z)>>1)
            +(wave(11*x-7*z)>>2)+(wave(11*x+11*z)>>2);
        return std::min(0x560,0x520-(h>>7));
    }
    void advance(const GuestMemory& m,u64 target){
        target=std::min(target,end);
        while(time<target){
            u64 until=std::min(target,(time/step+1)*step);
            if(!contact){
                for(auto& a:axes)a.integrate(double(until-time)/interval);
                const int surface=floorY(m,std::lround(axes[0].p),std::lround(axes[2].p))-86;
                if(std::lround(axes[1].p)>surface){
                    // Keep the guest's exact impact test and landing rules.
                    axes[1].p=surface+1;
                    contact=true;
                }
            }
            time=until;
            if(time%step==0)++steps;
        }
    }
public:
    bool running=false;
    u64 steps=0;
    void sync(Runtime& rt,u64 tick){
        if(!running)return;
        auto& m=rt.memory();
        if(!m.peek8(0x3ca10) || m.peek8(0x3ca0b) || m.peek8(0x3ca07)){
            running=false;
            return;
        }
        u64 now=tick*pal;
        advance(m,now>=end ? end : now/step*step);
        for(int i=0;i<3;++i){
            rt.write16(0x1060+i*2,u16(std::lround(axes[i].p)));
            rt.write16(0x1066+i*2,u16(std::lround(axes[i].v)));
        }
    }
    u32 begin(M68kState& cpu,Runtime& rt,u64 tick){
        auto& m=rt.memory();
        if(m.peek8(0x3ca09) || m.peek8(0x3ca07) || !m.peek8(0x3ca10)){
            running=false;
            return rt.blocks().find(0x66936)(cpu,rt);
        }
        time=tick*pal;
        end=time+interval;
        running=true;
        contact=false;
        for(int i=0;i<3;++i){
            auto& a=axes[i];
            a.p=s16(m.peek16(0x1060+2*i));
            a.v=s16(m.peek16(0x1066+2*i));
            a.g=i==1 ? s16(m.peek16(0xc9ea)) : 0;
            a.a=s16(cpu.d[3+i])-a.v+a.g;
            cpu.d[i]=s32(a.p);
            cpu.d[3+i]=s32(a.v);
        }
        return 0x6694a;
    }
    // Evaluate the small remainder for the display only. No game writes.
    std::array<float,5> view(const GuestMemory& m,u64 tick,int fraction) const {
        Lander sample=*this;
        // Just before a new control sample, carry the last force across
        // the fractional PAL period instead of freezing every sixth tick.
        if(running && tick*pal==end){
            sample.end+=pal;
            // $6672a cuts thrust at the ceiling even with the button held.
            if(axes[1].p < -0x3700 || m.peek16(0xc9de)<3)
                for(auto& a:sample.axes)a.a=a.g-(int(std::lround(a.v))>>6);
        }
        sample.advance(m,tick*pal+pal*std::clamp(fraction,0,999999)/1000000);
        return {float(sample.axes[0].p),float(sample.axes[1].p),float(sample.axes[2].p),
                float(steps),float(running)};
    }
};
