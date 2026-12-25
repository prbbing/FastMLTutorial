#include <initializer_list>
#include "stream_add.h"
#include <cassert>
int main() {
    for (int n : {1,17,1024}) {
        hls::stream<axis_word> a,b;
        for(int i=0;i<n;i++) { axis_word w; w.data=(i==0)?0xffffffffu:(unsigned)i;
            w.keep=15; w.strb=15; w.last=(i==n-1); a.write(w); }
        stream_add(a,b);
        for(int i=0;i<n;i++) { axis_word w=b.read(); unsigned x=(i==0)?0xffffffffu:(unsigned)i;
            assert(w.data.to_uint()==(unsigned)(x+5u)); assert(w.last==(i==n-1));
            assert(w.keep==15 && w.strb==15); }
        assert(a.empty() && b.empty());
    }
    return 0;
}
