#include "dnn_stream.h"
#include <fstream>
#include <vector>
#include <cassert>
#ifndef VECTOR_DIR
#error VECTOR_DIR required
#endif
int main() {
    std::ifstream f(std::string(VECTOR_DIR)+"/inputs.txt");
    assert(f.good());
    std::vector<unsigned> words; unsigned value;
    while(f>>value) words.push_back(value);
    assert(!words.empty() && words.size()%21==0);
    std::ofstream golden(std::string(VECTOR_DIR)+"/golden_bits.txt");
    assert(golden.good());
    // Repeated transactions of varying batch sizes, including single jets.
    size_t offset=0; unsigned packet=0;
    while(offset<words.size()/21) {
        size_t n=(packet++%3==0)?1:((packet%2)?17:64);
        if(offset+n>words.size()/21) n=words.size()/21-offset;
        hls::stream<axis_word> a,b;
        for(size_t j=0;j<n*21;j++) {
            axis_word w; w.data=words[offset*21+j]; w.keep=15; w.strb=15;
            w.last=(j==n*21-1); a.write(w);
        }
        dnn_stream(a,b);
        for(size_t j=0;j<n;j++) {
            input_t x[21]; result_t y[1];
            for(int i=0;i<21;i++) x[i].range(15,0)=words[(offset+j)*21+i];
            fastml_dnn(x,y);
            axis_word out=b.read(); unsigned expected=y[0].range(15,0).to_uint();
            assert(out.data.to_uint()==expected);
            assert(out.last==(j==n-1)); assert(out.keep==15 && out.strb==15);
            golden<<expected<<"\n";
        }
        assert(a.empty() && b.empty()); offset+=n;
    }
    return 0;
}
