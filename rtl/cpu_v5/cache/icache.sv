// ============================================================================
//        __
//   \\__/ o\    (C) 2021-2026  Robert Finch, Waterloo
//    \  __ /    All rights reserved.
//     \/_//     robfinch<remove>@finitron.ca
//       ||
//
//	icache.sv
//	- instruction cache 32kB, 8kB 4 way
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
// FOR ANY DIRECT, INDIRECT, INCHANNELENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
// DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
// SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
// CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
// OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
//
// Keeps track of the cache lines, tags, and victim cache.
// Detects a miss
//
// The icache returns a hi/lo pair of cache lines. This is to allow instructions
// to span cache lines.
//
// 3700 LUTs / 1700 FFs / 37 BRAMs		32kB cache
//
// ============================================================================

import const_pkg::*;
import wishbone_pkg::*;
import cache_pkg::*;
import capability_pkg::*;
import Qupls5_pkg::*;

module icache(rst,clk,ce,invce,snoop_adr,snoop_v,snoop_tid,invall,invline,
	nop,nop_o,
	ip,ip_asid,ip_o,ihit_o,ihit,ic_line_o,ic_valid,
	miss_vadr,miss_asid,miss_v,
	ic_line_i,wway,wr_ic,
	dp, dhit_o, dc_line_o, dc_valid, port, port_i
	);
parameter CORENO = 6'd1;
parameter CHANNEL = 6'd0;
parameter WAYS = 4;
parameter LINES = 64;
parameter LOBIT = 6;
parameter NVICTIM = 4;
localparam HIBIT=$clog2(LINES)-1+LOBIT;
localparam TAGBIT = HIBIT+1;	//14	+1 more for odd/even lines
localparam LOG_WAYS = $clog2(WAYS)-1;
// What to fill an empty cache line with.
parameter NOP = 8'd255;

input rst;
input clk;
input ce;
input invce;
input cpu_types_pkg::address_t snoop_adr;
input snoop_v;
input wishbone_pkg::wb_tranid_t snoop_tid;
input invall;
input invline;
input Qupls5_pkg::pc_address_ex_t ip;
input cpu_types_pkg::asid_t ip_asid;
output Qupls5_pkg::pc_address_ex_t ip_o;
output reg ihit_o;
output reg ihit;
output ICacheLine ic_line_o;
output reg ic_valid;
output cpu_types_pkg::code_address_t miss_vadr;
output cpu_types_pkg::asid_t miss_asid;
output reg miss_v;
input ICacheLine ic_line_i;
input [LOG_WAYS:0] wway;
input wr_ic;
input nop;
output nop_o;
// Data port I/Os
input cpu_types_pkg::code_address_t dp;
output reg dhit_o;
output ICacheLine dc_line_o;
output reg dc_valid;
output reg port;
input port_i;


reg icache_wr;			// write the line
reg icache_wrd;			// write the data port
reg icache_wr2;
ICacheLine ic_line, dc_line;
reg [LOG_WAYS:0] ic_rway;
cpu_types_pkg::code_address_t dp2;
cache_tag_t [WAYS-1:0] victag;
cache_tag_t victagd;
wire [LINES-1:0] valid [0:WAYS-1];
reg [LINES-1:0] validd [0:0];
cache_tag_t [WAYS-1:0] ptags;
cache_tag_t ptagsd;

// Victim cache signals
reg victim_wr;
ICacheLine victim_line;
wire vc;													// output is valid
ICacheLine victim_line;
ICacheLine victim_cache_line;			// output lines from cache

reg icache_wrd2;
reg iel;					// increment even line

wire ihit1;
wire dhit1;
reg ihit2;
reg dhit2;
wire ihit2;
wire valid2, valid2d;
reg nop2;

// Write controls
always_comb icache_wr = wr_ic && !port_i;
always_comb icache_wrd = wr_ic && port_i;

always_ff @(posedge clk)
	icache_wr2 <= icache_wr;
always_ff @(posedge clk)
	icache_wrd2 <= icache_wrd;


always_ff @(posedge clk)
if (ce)
	nop2 <= nop;
assign nop_o = nop2;

// Pipeline address inputs
always_ff @(posedge clk)
if (rst) begin
	ip_o.stream <= 7'd1;
	ip_o.cap.base <= 64'h0;
	ip_o.cap.top <= 65'h10000000000000000;
	ip_o.cap.perms <= 24'hffffff;
	ip_o.cap.flags <= 4'h0;
	ip_o.cap.otype <= 24'hffffff;
	ip_o.cap.resv <= 3'b0;
	ip_o.cap.offset <= 64'h0;
end
else begin
	if (ce)
		ip_o <= ip;
end

always_ff @(posedge clk)
if (ce)
	dp2 <= dp;

// Cache hit signals
// Valid hit only if both even and odd lines are hit.
always_comb
	ihit = ihit1;

always_ff @(posedge clk)
if (rst)
	ihit2 <= 1'b0;
else begin
	if (ce)
		ihit2 <= ihit1;
end
always_ff @(posedge clk)
if (rst)
	ihit_o <= 1'b0;
else begin
	if(ce)
		ihit_o <= ihit;
end

always_ff @(posedge clk)
if (rst)
	dhit2 <= 1'b0;
else begin
	if (ce)
		dhit2 <= dhit1;
end
always_ff @(posedge clk)
if (rst)
	dhit_o <= 1'b0;
else begin
	if (ce)
		dhit_o <= dhit1;
end

always_comb
	ic_valid = valid2;

always_comb
	dc_valid = valid2d;

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// Cache RAMs
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

// 512 wide x 256 deep, 1 cycle read latency.
sram_512x256_1rw1r uicm
(
	.rst(rst),
	.clk(clk),
	.ce(ce),
	.wr(icache_wr),
	.wadr({wway,ic_line_i.vtag[HIBIT:LOBIT]}),
	.radr({ic_rway,ip.cap.offset[HIBIT:LOBIT]}),
	.i(ic_line_i.data),
	.o(ic_line.data),
	.wo(victim_line.data)
);

sram_1r1w
#(
	.WID(cache_pkg::ICacheLineWidth),
	.DEP(LINES)
)
uicmd
(
	.rst(rst),
	.clk(clk),
	.ce(ce),
	.wr(icache_wrd),
	.wadr(ic_line_i.vtag[HIBIT:LOBIT]),
	.radr(dp[HIBIT:LOBIT]),
	.i(ic_line_i.data),
	.o(dc_line.data)
);

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// Victim Cache
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// Address of the victim line is the address of the update line.
// Write the victim cache if updating the cache and the victim line is valid.
always_ff @(posedge clk)
if (icache_wr) begin
	victim_line.vtag <= ic_line_i.vtag;
	victim_line.ptag <= ic_line_i.ptag;
end

always_ff @(posedge clk)
if (icache_wr)
	victim_line.v <= {4{valid[{wway,ic_line_i.vtag[HIBIT:LOBIT]}]}};

always_ff @(posedge clk)
if ((icache_wr) && NVICTIM > 0)
	victim_wr <= valid[{wway,ic_line_i.vtag[HIBIT:LOBIT]}];
else
	victim_wr <= 1'b0;

// Victim data comes from old data in the line that is being updated.
always_ff @(posedge clk)
	if (icache_wr2)
		victim_line.data <= victim_line.data;

always_ff @(posedge clk)
	if (icache_wr2)
		victim_line.m <= FALSE;

victim_cache
#(
	.CORENO(CORENO),
	.CHANNEL(CHANNEL),
	.NVICTIM(NVICTIM),
	.LOBIT(LOBIT)
)
uvc1
(
	.rst(rst),
	.clk(clk),
	.wr(victim_wr),
	.line(victim_line),
	.snoop_v(snoop_v),
	.snoop_tid(snoop_tid),
	.snoop_adr(snoop_adr),
	.ip(ip.cap.offset),
	.vc(vc),
	.line_o(victim_cache_line)
);

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// Cache line outputs
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

// Get even/odd lines and swap them into hi,lo based on address.
always_comb
if (rst) begin
	ic_line_o.data = {16{Qupls5_pkg::fnNopInsn()}};
	ic_line_o.v = 4'hF;
	ic_line_o.m = 1'b0;
	ic_line_o.vtag = Qupls5_pkg::RSTPC;
	ic_line_o.ptag = Qupls5_pkg::RSTPC;
end
else begin
	ic_line_o.data = {16{Qupls5_pkg::fnNopInsn()}};
	ic_line_o.v = 4'hF;
	ic_line_o.m = 1'b0;
	ic_line_o.vtag = Qupls5_pkg::RSTPC;
	ic_line_o.ptag = Qupls5_pkg::RSTPC;
	if (vc) begin
		ic_line_o = victim_cache_line;
		ic_line_o.v = 4'hF;
	end
	else begin
		ic_line_o = {$bits(ICacheLine){1'b0}};
		ic_line_o.v = {4{ihit2}};
		ic_line_o.vtag = {ip_o.cap.offset[$bits(cpu_types_pkg::address_t)-1:LOBIT],{LOBIT{1'b0}}};
		ic_line_o.data = ic_line.data;
	end
end

always_comb
begin
	dc_line_o.v = {4{dhit2}};
	dc_line_o.m = 1'b0;
	dc_line_o.vtag = {dp2[$bits(cpu_types_pkg::address_t)-1:LOBIT],{LOBIT{1'b0}}};
	dc_line_o.ptag = {dp2[$bits(cpu_types_pkg::address_t)-1:LOBIT],{LOBIT{1'b0}}};
	dc_line_o.data = dc_line.data;
end

cache_tag
#(
	.LINES(LINES),
	.WAYS(WAYS),
	.TAGBIT(TAGBIT),
	.HIBIT(HIBIT),
	.LOBIT(LOBIT)
)
uictag
(
	.rst(rst),
	.clk(clk),
	.wr(icache_wr),
	.vadr_i(ic_line_i.vtag),
	.padr_i(ic_line_i.ptag),
	.way(wway),
	.rclk(clk),
	.ndx(ip.cap.offset[HIBIT:LOBIT]),	// virtual index (same bits as physical address)
	.tag(victag),
	.sndx(snoop_adr[HIBIT:LOBIT]),
	.ptag(ptags)
);

cache_tag
#(
	.LINES(LINES),
	.WAYS(1),
	.TAGBIT(TAGBIT),
	.HIBIT(HIBIT),
	.LOBIT(LOBIT)
)
uictagd
(
	.rst(rst),
	.clk(clk),
	.wr(icache_wrd),
	.vadr_i(ic_line_i.vtag),
	.padr_i(ic_line_i.ptag),
	.way(1'b0),
	.rclk(clk),
	.ndx(dp[HIBIT:LOBIT]),	// virtual index (same bits as physical address)
	.tag(victagd),
	.sndx(snoop_adr[HIBIT:LOBIT]),
	.ptag(ptagsd)
);

cache_hit
#(
	.LINES(LINES),
	.TAGBIT(TAGBIT),
	.WAYS(WAYS)
)
uichit
(
	.clk(clk),
	.adr(fnUcGetAddress(ip.cap)),
	.ndx(ip.cap.offset[HIBIT:LOBIT]),	// ToDo fix this <-
	.tag(victag),
	.valid(valid),
	.hit(ihit1),
	.rway(ic_rway),
	.cv(valid2)
);

cache_hit
#(
	.LINES(LINES),
	.TAGBIT(TAGBIT),
	.WAYS(1)
)
uichitd
(
	.clk(clk),
	.adr(dp),
	.ndx(dp[HIBIT:LOBIT]),
	.tag(victagd),
	.valid(validd),
	.hit(dhit1),
	.rway(),
	.cv(valid2d)
);

icache_valid_bits
#(
	.CORENO(CORENO),
	.CHANNEL(CHANNEL),
	.LINES(LINES),
	.WAYS(WAYS),
	.HIBIT(HIBIT),
	.LOBIT(LOBIT),
	.TAGBIT(TAGBIT)
)
uicvb 
(
	.rst(rst),
	.clk(clk),
	.invce(invce),
	.invline(invline),
	.invall(invall),
	.wr(icache_wr),
	.wway(wway),
	.line(ic_line_i),
	.ptags(ptags),
	.snoop_v(snoop_v),
	.snoop_tid(snoop_tid),
	.snoop_adr(snoop_adr),
	.valid(valid)
);

initial begin
validd[0] = 'd0;
end

always_ff @(posedge clk)
if (rst) begin
end
else begin
	if (icache_wrd)
		validd[0][ic_line_i.vtag[HIBIT:LOBIT]] <= 1'b1;
	else if (invce) begin
		if (invline)
			validd[0][ic_line_i.vtag[HIBIT:LOBIT]] <= 1'b0;
		else if (invall)
			validd[0] <= 'd0;
	end
	// Two different virtual addresses pointing to the same physical address will
	// end up in the same set as long as the cache is smaller than a memory page
	// in size. So, there is no need to compare every physical address, just every
	// address in a set will do.
	if (snoop_v && (snoop_tid.core!=CORENO || snoop_tid.channel != CHANNEL)) begin
		/*
		if (snoop_adr[$bits(cpu_types_pkg::address_t)-1:TAGBIT]==ptagsd)
			validd[0][snoop_adr[HIBIT:LOBIT]] <= 1'b0;
		*/
	end
end

// Set miss address

always_ff @(posedge clk)
begin
	if (!ihit1) begin
		miss_vadr <= fnUcGetAddress(ip.cap);
		miss_vadr[LOBIT-1:0] <= 8'd0;
	end
	else
		miss_vadr <= 32'hFFFD0000;
end

always_ff @(posedge clk)
begin
	if (!ihit1)
		miss_v <= VAL;
	else
		miss_v <= INV;
end

always_ff @(posedge clk)
	miss_asid <= ip_asid;

always_ff @(posedge clk)
begin
	if (!ihit1)
		port = 1'b0;
	else
		port = 1'b0;
end

endmodule
