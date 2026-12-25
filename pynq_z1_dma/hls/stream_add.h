#pragma once
#include <ap_axi_sdata.h>
#include <hls_stream.h>
typedef ap_axiu<32,0,0,0> axis_word;
void stream_add(hls::stream<axis_word>& in_stream, hls::stream<axis_word>& out_stream);
