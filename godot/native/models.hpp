#pragma once
#include <unordered_set>

// Local coordinates in game units, with positive heights above the anchor.
struct P {
    float x,y,z;
    P operator+(P b) const {return {x+b.x,y+b.y,z+b.z};}
    P operator-(P b) const {return {x-b.x,y-b.y,z-b.z};}
    P operator*(float k) const {return {x*k,y*k,z*k};}
    float dot(P b) const {return x*b.x+y*b.y+z*b.z;}
    P cross(P b) const {return {y*b.z-z*b.y,z*b.x-x*b.z,x*b.y-y*b.x};}
    P unit() const {return *this*(1.f/std::sqrt(std::max(1e-8f,dot(*this))));}
};
struct Detail {
    static constexpr u32 slate=0x28394b, metal=0x859ca7, white=0xe8e7ce,
        glass=0x164266, aqua=0x54efff, orange=0xff6928, red=0xce3a2c;
    struct Triangle {P a,b,c; u32 colour;};
    std::vector<Triangle> mesh;
    void tri(P a,P b,P c,u32 col){mesh.push_back({a,b,c,col});}
    void quad(P a,P b,P c,P d,u32 col){tri(a,b,c,col);tri(a,c,d,col);}
    // Frustum with independently sized top, used for eaves and glazing.
    void block(P p,float x,float z,float h,u32 col,float top=1) {
        P a=p+P{-x,0,-z},b=p+P{x,0,-z},c=p+P{x,0,z},d=p+P{-x,0,z};
        P e=p+P{-x*top,h,-z*top},f=p+P{x*top,h,-z*top},
          g=p+P{x*top,h,z*top},j=p+P{-x*top,h,z*top};
        quad(a,b,f,e,col);quad(b,c,g,f,col);quad(c,d,j,g,col);quad(d,a,e,j,col);
        quad(e,f,g,j,col);quad(d,c,b,a,col);
    }
    void cone(P p,float r,float h,u32 col,int sides=7,float phase=0) {
        auto rim=[&](int i){
            float t=phase+i*6.2831853f/sides;
            return p+P{r*std::cos(t),0,r*std::sin(t)};
        };
        for(int i=0;i<sides;i++) {
            tri(rim(i),rim(i+1),p+P{0,h,0},col);
            tri(rim(i+1),rim(i),p,col);
        }
    }
    void tree(u32 model,bool far) {
        if(model==0x4bc38){
            for(int s=-1;s<=1;s++) cone({s*62.f,-12,0},72,s==0?163:111, s==0?0x559936:0x277147,5);
            return;
        }
        bool pine=model==0x4bbe6 || model==0x4bb94;
        float h=model==0x4b9be?561:model==0x4bbe6?403:345;
        block({0,-48,0},20,19,h*.76f,0x70452d,.55f);
        if(pine){
            cone({0,h*.16f,0},99,h*.57f,0x104f45,6);
            if(!far) cone({0,h*.38f,0},81,h*.49f,0x177552,7,.24f);
            cone({0,h*.57f,0},63,h*.43f,0x429842,6,.53f);
        } else {
            // Layered, slightly asymmetric broadleaf crowns.
            for(int i=0;i<(far?3:6);i++) {
                float t=i*2.4f, r= i?97:116;
                P p={i?84*std::cos(t):0,h*(i?.69f:.81f),i?77*std::sin(t):0};
                cone(p,r,i?95:93,i?(i%2?0x55a537:0x329449):0x8dbd40,6,t);
                cone(p,r,-82,i?0x206d3c:0x388534,6,t);
            }
        }
    }
    void house(u32 model,bool far){
        float w=model==0x4c0bc?192:128;
        float z=model==0x4c2dc?166:128;
        float h=model==0x4bfb6?192:131;
        block({0,-48,0},w+6,z+6,78,slate);
        block({0,28,0},w,z,h-28,white);
        block({0,h,0},w+20,z+19,13,0x643536);
        block({0,h+13,0},w+18,z+18,76,0xc84b2f,.12f);
        block({0,29,-z-3},27,5,77,slate);
        if(far)return;
        for(float s:{-1.f,1.f}){
            block({s*w*.61f,62,-z-4},30,6,37,glass);
            block({s*w*.61f,88,-z-11},28,1,8,aqua);
            block({s*(w+3),60,0},5,z*.72f,40,glass);
            block({s*(w+8),89,0},2,z*.69f,7,aqua);
        }
        block({w*.5f,h,33},16,20,98,slate);
        block({w*.5f,h+95,33},21,24,10,metal);
    }
    void tower(bool far){
        block({0,-21,0},109,109,53,slate,.82f);
        block({0,31,0},68,68,234,red,.6f);
        block({0,250,0},47,47,32,white);
        cone({0,281,0},64,162,red,8);
        if(far)return;
        for(float s:{-1.f,1.f}){
            for(float t:{-1.f,1.f}){
                P a={s*103,26,t*90},b={s*39,218,t*36};
                quad(a,b,b+P{0,17,0},a+P{-s*53,0,0},orange);
            }
        }
        block({0,80,0},66,66,15,white);
        block({0,226,0},50,50,17,slate);
        block({0,239,0},51,51,7,aqua);
        block({0,427,0},7,7,21,orange);
    }
    void mast(){
        block({0,-22,0},82,82,66,slate,.82f);
        block({0,43,0},61,61,150,white,.48f);
        block({0,181,0},43,43,24,glass);
        block({0,204,0},44,44,10,aqua);
        block({0,213,0},36,36,113,metal,.7f);
        block({0,302,0},47,47,29,slate);
    }
    void scanner(){
        // A shallow rotating reflector with an elliptical rim and feed horn.
        auto rim=[](int i){
            float angle=i*.39269908f;
            return P{268*std::cos(angle),91*std::sin(angle),68};
        };
        for(int i=0;i<16;i++){
            P a=rim(i),b=rim(i+1),d={0,0,-15};
            tri(a,b,{0,0,-49},i%2?white:0xc4dce1);
            tri(a+d,b+d,{0,0,-74},i%2?metal:slate);
            quad(a,b,b+d,a+d,orange);
        }
        block({0,-7,65},7,125,14,slate);
        block({0,-16,186},15,16,32,aqua);
    }
    explicit Detail(u32 model,bool far){
        if(model==0x4d272) mast();
        else if(model==0x4d1c8) scanner();
        else if(model==0x4c52a) tower(far);
        else if(model>=0x4bfb6) house(model,far);
        else tree(model,far);
    }
};

struct ModelLibrary {
    std::unordered_map<u32,u32> records;
    std::unordered_map<u32,Detail> cache;
    std::unordered_set<u64> drawn;
    std::vector<P> scanners;
    void begin(const GuestMemory& m){
        drawn.clear();
        scanners.clear();
        if(!records.empty())return;
        // The player keeps the original hull and orientation from the game.
        for(u32 model:{0x4b906,0x4b9be,0x4bb94,0x4bbe6,0x4bc38,
                       0x4bfb6,0x4c0bc,0x4c2dc,0x4c52a,0x4d272,0x4d1c8}){
            u32 first=model+6+m.peek16(model+6);
            for(unsigned i=0;i<=m.peek16(model+4) && i<64;++i) records[first+i*22]=model;
        }
    }
    template<class V,class Emit>
    bool replace(const GuestMemory& m,u32 record,const V* v,u32 rgb,Emit emit){
        auto point=[&](int i){return P{v[i].x,-v[i].y,v[i].z};};
        // Split the forward face in its own plane. Every outer edge still
        // uses the original transformed points, even during a steep bank.
        if(record==0x4b67c){
            P a=point(0), b=point(1), apex=point(2);
            auto band=[&](float lo,float hi,u32 colour){
                P l=a+(apex-a)*lo, r=b+(apex-b)*lo;
                P u=a+(apex-a)*hi, v=b+(apex-b)*hi;
                emit(l,r,v,colour);
                if(hi<1) emit(l,v,u,colour);
            };
            band(0,.35f,rgb);
            band(.35f,.40f,Detail::slate);
            band(.40f,.59f,Detail::glass);
            band(.59f,.645f,0x63d5ed);
            band(.645f,.69f,Detail::slate);
            band(.69f,1,rgb);
            return true;
        }
        if(record==0x4b72c){
            // The original triangular lift nozzle sits on the belly.
            P a=point(0),b=point(1),c=point(2),mid=(a+b+c)*(1.f/3);
            P lift=(a-b).cross(c-b).unit();
            if(lift.dot(mid)>0) lift=lift*(-1);
            auto plate=[&](float scale,float depth,u32 colour){
                auto at=[&](P p){return mid+(p-mid)*scale+lift*depth;};
                emit(at(a),at(b),at(c),colour);
            };
            plate(1,1,Detail::metal);
            plate(.82f,2,0x873918);
            plate(.59f,3,Detail::orange);
            return true;
        }
        auto entry=records.find(record);
        if(entry==records.end()){
            // Enemy panels follow the exact animated triangles, including variants.
            if(record<0x4c65e || record>=0x4d1c8 || point(0).z>9500)return false;
            P a=point(0),b=point(1),c=point(2),mid=(a+b+c)*(1.f/3);
            P n=(b-a).cross(c-a).unit();
            if(n.dot(mid)>0)n=n*(-1);
            emit(a,b,c,0x26394b);
            auto inset=[&](P p){return p*.86f+mid*.14f+n*1.5f;};
            emit(inset(a),inset(b),inset(c),rgb);
            if((rgb&255)>150)emit(mid+n*3,inset(a)+n*2,(mid+b)*.5f+n*3,0x54efff);
            return true;
        }
        u32 model=entry->second;
        P local[3];
        for(int i=0;i<3;i++){
            u32 id=(m.peek32(record+4*i)-0x1104)/8;
            if(id>31)return false;
            u32 p=model+8+id*6;
            local[i]={float(s16(m.peek16(p))),-float(s16(m.peek16(p+2))),float(s16(m.peek16(p+4)))};
        }
        P origin=point(0)-local[0];
        bool far=origin.z>8704 || origin.z< -8704;
        if(model!=0x4d1c8) {
            // Group all visible faces by the original object anchor.
            u64 key=(u64(model)<<32)|(u32(u16(std::lround(origin.x)))<<16)|u16(std::lround(origin.z));
            if(!drawn.insert(key).second)return true;
        }
        const auto& mesh=cache.try_emplace(model*2+far,model,far).first->second.mesh;
        if(model!=0x4d1c8){
            for(auto& t:mesh)emit(t.a+origin,t.b+origin,t.c+origin,t.colour);
        } else {
            // Recover the reflector pose from a visible face after PAL interpolation.
            P x=(local[1]-local[0]).unit(),z=x.cross(local[2]-local[0]).unit(),y=z.cross(x);
            P u=(point(1)-point(0)).unit(),w=u.cross(point(2)-point(0)).unit(),b=w.cross(u);
            auto pose=[&](P p){
                p=p-local[0];
                return point(0)+u*p.dot(x)+b*p.dot(y)+w*p.dot(z);
            };
            if(model==0x4d1c8){
                // Adjacent faces can have slightly different integer rounding.
                P centre=pose({});
                for(auto other:scanners)if((centre-other).dot(centre-other)<1024)return true;
                scanners.push_back(centre);
            }
            for(auto& t:mesh)emit(pose(t.a),pose(t.b),pose(t.c),t.colour);
        }
        return true;
    }
};
