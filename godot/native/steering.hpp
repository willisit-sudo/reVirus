#pragma once

// Run only the original mouse-to-bank calculation against a private copy
// of the lookup tables. No chipset, physics, timers or gameplay writes.
class Steering {
    GuestMemory scratch;
    Runtime math{scratch};
    std::array<s16,9> matrix{};
    int x=0,y=0;
    bool ready=false, preview=false, emitted=false;
    u64 serial=0, controls=0;
public:
    const std::array<s16,9>& aim(const FlightClock& clock) const {
        return preview ? matrix : clock.orientation;
    }
    bool sample(Runtime& rt,FlightClock& clock,u64 scene,int dx,int dy){
        auto& m=rt.memory();
        emitted=false;
        const bool was=preview;
        const bool newScene=serial!=scene;
        const bool accepted=controls!=clock.controls;
        controls=clock.controls;
        if(newScene){preview=false;serial=scene;}
        if(!clock.active() || !clock.hasSample || m.peek8(0x3ca09) ||
            m.peek8(0x3ca0c) || m.peek8(0x3ca0b) || !m.peek8(0x3ca10)){
            preview=false;
            return was;
        }
        auto aim=clock.mouse(rt);
        int mx=s16(aim[0]+dx), my=s16(aim[1]+dy);
        if(mx==clock.sampleX && my==clock.sampleY){
            // The guest has accepted this input. Hold the matching pose
            // until the new scene is ready, without previewing a second turn.
            if(accepted && !newScene){
                matrix=clock.orientation;
                x=mx; y=my; preview=true;
                return true;
            }
            if(preview && (x!=mx || y!=my))preview=false;
            return was!=preview;
        }
        if(!accepted && preview && mx==x && my==y)return false;
        x=mx; y=my;
        if(!ready){
            scratch.add_ram(0,0x80000,RegionKind::Chip,PERM_RWX);
            scratch.load(0x4dbd0,m.host_ptr(0x4dbd0),0x1000);
            ready=true;
        }
        scratch.write32(0xc9e2,m.peek32(0xc9e2));
        M68kState c{};
        c.a[7]=0x7ff00;
        c.d[0]=x; c.d[1]=y;
        math.push32(c,0x66756); // Return directly to the angular rate limiter.
        c.pc=0x66610;
        for(int i=0;i<256 && c.pc!=0x667b6;++i){
            auto fn=rt.blocks().find(c.pc);
            if(!fn)break;
            c.pc=fn(c,math);
        }
        preview=c.pc==0x667b6;
        if(preview) for(int i=0;i<9;++i)matrix[i]=s16(scratch.peek16(0x1084+2*i));
        return preview || was;
    }

    template<class V,class Emit>
    bool draw(u32 record,const V*,int hullY,const GuestMemory& mem,Chipset& chip,ModelLibrary& models,Emit emit,const FlightClock& clock,bool surround){
        // The guest only submits faces seen from its fixed viewpoint.
        // Emit the closed hull once for both eyes, including during a bank.
        const bool closed=surround && clock.hasSample && clock.active();
        if((!preview && !closed) || record<0x4b67c || record>0x4b72c)return false;
        if(emitted)return true;
        emitted=true;
        const auto& rotation=aim(clock);
        auto rotate=[&](u32 address){
            auto axis=[&](int k){
                int n=0;
                for(int i=0;i<3;++i)n+=2*((s16(mem.peek16(address+i*2))*rotation[k+i])>>16);
                return float(n);
            };
            return P{axis(0),axis(3),axis(6)};
        };
        P centre{float(s16(mem.peek16(0x106c))),float(hullY),float(s16(mem.peek16(0x1070)))};
        for(u32 r=0x4b67c;r<=0x4b72c;r+=22){
            if(!closed && rotate(r-6).dot(centre)>0)continue;
            P face[3];
            for(int i=0;i<3;++i){
                auto index=(mem.peek32(r+i*4)-0x1104)/8;
                if(index>=9)return true;
                face[i]=centre+rotate(0x4b640+6*index);
            }
            auto colour=chip.peek_register(0x180+2*(mem.peek16(r+14)&15));
            u32 rgb=(((colour>>8)&15)<<16 | ((colour>>4)&15)<<8 | (colour&15))*17;
            if(!models.replace(mem,r,face,rgb,emit)){
                for(auto& v:face)v.y=-v.y;
                emit(face[0],face[1],face[2],rgb);
            }
        }
        return true;
    }
};
