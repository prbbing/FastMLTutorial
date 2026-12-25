#include "dnn_stream.h"
// One invocation processes one packet containing an integral number of jets.
// Host must send 21 words per jet and TLAST only on the final feature.
void dnn_stream(hls::stream<axis_word>& in_stream, hls::stream<axis_word>& out_stream) {
#pragma HLS INTERFACE axis port=in_stream
#pragma HLS INTERFACE axis port=out_stream
#pragma HLS INTERFACE s_axilite port=return bundle=control
    bool last=false;
    do {
        input_t x[21]; result_t y[1];
#pragma HLS ARRAY_PARTITION variable=x complete
#pragma HLS ARRAY_PARTITION variable=y complete
        for(int i=0;i<21;i++) {
            axis_word w=in_stream.read();
            x[i].range(15,0)=w.data.range(15,0);
            last=w.last; // legal packets assert last only at jet boundaries
        }
        fastml_dnn(x,y);
        axis_word o;
        o.data=0; o.data.range(15,0)=y[0].range(15,0);
        o.keep=15; o.strb=15; o.last=last;
        out_stream.write(o);
    } while(!last);
}
