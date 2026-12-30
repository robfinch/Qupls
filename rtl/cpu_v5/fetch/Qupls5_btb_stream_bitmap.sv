// ============================================================================
//        __
//   \\__/ o\    (C) 2023-2026  Robert Finch, Waterloo
//    \  __ /    All rights reserved.
//     \/_//     robfinch<remove>@finitron.ca
//       ||
//
//
// BSD 3-Clause License
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are met:
//
// 1. Redistributions of source code must retain the above copyright notice, this
//    list of conditions and the following disclaimer.
//
// 2. Redistributions in binary form must reproduce the above copyright notice,
//    this list of conditions and the following disclaimer in the documentation
//    and/or other materials provided with the distribution.
//
// 3. Neither the name of the copyright holder nor the names of its
//    contributors may be used to endorse or promote products derived from
//    this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
// AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
// IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
// DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
// FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
// DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
// SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
// CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
// OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
//  2450 LUTs / 1075 FFs / 0 BRAMs                           
// ============================================================================

import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_btb_stream_bitmap(rst, clk, en, act_stream, free_stream,
	alloc_stream, new_stream, dep_stream, strm_bitmap, next_strm_bitmap);
parameter THREADS = Qupls5_pkg::THREADS;
parameter XSTREAMS = Qupls5_pkg::XSTREAMS;
input rst;
input clk;
input en;
input cpu_types_pkg::pc_stream_t act_stream;
input alloc_stream;
input [XSTREAMS*THREADS-1:0] free_stream;
output cpu_types_pkg::pc_stream_t [THREADS-1:0] new_stream;
output Qupls5_pkg::dep_stream_t [XSTREAMS-1:0] dep_stream;
output reg [XSTREAMS*THREADS-1:0] strm_bitmap;
output reg [XSTREAMS*THREADS-1:0] next_strm_bitmap;

integer n3,n4,n6;

// Least significant stream is always dead and cannot be allocated.
wire [5:0] ffz [0:3];
generate begin : gFFZ
	if (XSTREAMS==32) begin
wire [5:0] ffz0a,ffz1a,ffz2a,ffz3a,ffz4a;
ffz48 uffz0 (.i({16'hFFFF,strm_bitmap[ 31: 1],1'b1}), .o(ffz0a));
if (THREADS > 1) ffz48 uffz1 (.i({16'hFFFF,strm_bitmap[ 63:33],1'b1}), .o(ffz1a));
if (THREADS > 2) ffz48 uffz2 (.i({16'hFFFF,strm_bitmap[ 95:65],1'b1}), .o(ffz2a));
if (THREADS > 3) ffz48 uffz3 (.i({16'hFFFF,strm_bitmap[127:97],1'b1}), .o(ffz3a));
assign ffz[0] = ffz0a[4:0];
assign ffz[1] = ffz1a[4:0];
assign ffz[2] = ffz2a[4:0];
assign ffz[3] = ffz3a[4:0];
end
else if (XSTREAMS==16) begin
wire [4:0] ffz0a,ffz1a,ffz2a,ffz3a,ffz4a;
ffz24 uffz0 (.i({8'hFF,strm_bitmap[ 15: 1],1'b1}), .o(ffz0a));
if (THREADS > 1) ffz24 uffz1 (.i({8'hFF,strm_bitmap[ 31:17],1'b1}), .o(ffz1a));
if (THREADS > 2) ffz24 uffz2 (.i({8'hFF,strm_bitmap[ 47:33],1'b1}), .o(ffz2a));
if (THREADS > 3) ffz24 uffz3 (.i({8'hFF,strm_bitmap[ 63:49],1'b1}), .o(ffz3a));
assign ffz[0] = ffz0a[3:0];
assign ffz[1] = ffz1a[3:0];
assign ffz[2] = ffz2a[3:0];
assign ffz[3] = ffz3a[3:0];
end
else if (XSTREAMS==8) begin
wire [3:0] ffz0a,ffz1a,ffz2a,ffz3a,ffz4a;
ffz12 uffz0 (.i({4'hF,strm_bitmap[ 7: 1],1'b1}), .o(ffz0a));
if (THREADS > 1) ffz12 uffz1 (.i({4'hF,strm_bitmap[ 15:9],1'b1}), .o(ffz1a));
if (THREADS > 2) ffz12 uffz2 (.i({4'hF,strm_bitmap[ 23:17],1'b1}), .o(ffz2a));
if (THREADS > 3) ffz12 uffz3 (.i({4'hF,strm_bitmap[ 31:25],1'b1}), .o(ffz3a));
assign ffz[0] = ffz0a[2:0];
assign ffz[1] = ffz1a[2:0];
assign ffz[2] = ffz2a[2:0];
assign ffz[3] = ffz3a[2:0];
end
end
endgenerate

generate begin : gStrmBitmap

always_comb
	begin
		next_strm_bitmap = strm_bitmap;
		for (n4 = 0; n4 < THREADS; n4 = n4 + 1)
			next_strm_bitmap[XSTREAMS*n4] = 1'b1;
		next_strm_bitmap = (next_strm_bitmap & ~free_stream);
		for (n4 = 0; n4 < THREADS; n4 = n4 + 1)
			next_strm_bitmap = next_strm_bitmap | ({64'd0,en & alloc_stream} << ffz[n4]);
	end

always_ff @(posedge clk)
	if (rst) begin
		strm_bitmap <= {XSTREAMS*THREADS{1'b0}};
		strm_bitmap[1:0] <= 2'h3;
		if (THREADS>1) strm_bitmap[XSTREAMS*1+1:XSTREAMS*1] <= 2'h3;
		if (THREADS>2) strm_bitmap[XSTREAMS*2+1:XSTREAMS*2] <= 2'h3;
		if (THREADS>3) strm_bitmap[XSTREAMS*3+1:XSTREAMS*3] <= 2'h3;
	end
	else
		strm_bitmap <= next_strm_bitmap;

always_ff @(posedge clk)
	if (rst)
		new_stream <= 5'd1;
	else begin
		if (en & alloc_stream)
			new_stream[act_stream.thread] <= ffz[act_stream.thread];
	end

// The dependent stream array must be reset to zeros on a reset for proper
// operation.
always_ff @(posedge clk)
if (rst) begin
	foreach (dep_stream[n3])
		dep_stream[n3] <= {$bits(Qupls5_pkg::dep_stream_t){1'b0}};
end
else begin
	if (en) begin
		if (alloc_stream) begin
			// The active stream has a new dependency.
			dep_stream[act_stream.stream].deps[ffz[act_stream.thread]] <= 1'b1;
			// new stream inherits all dependencies of the current one.
			dep_stream[ffz[act_stream.thread]].deps <= dep_stream[act_stream.stream].deps;
			dep_stream[ffz[act_stream.thread]].deps[ffz[act_stream.thread]] <= 1'b1;
			dep_stream[ffz[act_stream.thread]].parent <= act_stream.stream;
		end
		foreach (dep_stream[n3]) begin
			for (n6 = 0; n6 < THREADS; n6 = n6 + 1)
				if (free_stream[n3+XSTREAMS*n6]) begin
					dep_stream[n3].deps <= {XSTREAMS{1'b0}};
					dep_stream[n3].parent <= 5'd0;
				end
		end
	end
end
end
endgenerate

endmodule
