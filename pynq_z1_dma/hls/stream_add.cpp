#include "stream_add.h"
void stream_add(hls::stream<axis_word>& in_stream, hls::stream<axis_word>& out_stream) {
#pragma HLS INTERFACE axis port=in_stream
#pragma HLS INTERFACE axis port=out_stream
#pragma HLS INTERFACE s_axilite port=return bundle=control
    axis_word word;
    do {
#pragma HLS PIPELINE II=1
        word = in_stream.read();
        word.data = word.data + 5; // uint32 modulo arithmetic; preserve packet sidebands
        out_stream.write(word);
    } while (!word.last);
}
