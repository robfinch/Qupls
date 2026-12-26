// ============================================================================
//        __
//   \\__/ o\    (C) 2026  Robert Finch, Waterloo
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
//
// Set the checkpoint RAM input.
// For checkpoint establishment the current read value is desired.
// For normal operation the write output port is used.

// For input to the checkpoint ram the updated map before the end of the clock
// cycle is needed.
// ============================================================================

import const_pkg::*;
import Qupls5_pkg::*;

module Qupls5_set_history_map(rst, clk, en, restore, cmt, prn, arn, freevals,
	do_commit, tags2free, restore_map, next_history_map, history_map);
parameter MWIDTH = Qupls5_pkg::MWIDTH;
parameter PREGS = Qupls5_pkg::PREGS;
parameter NRENAME = MWIDTH*6;
parameter GBIT = 3;
parameter DEP = 5;
parameter TAP = 1;
input rst;
input clk;
input en;
input restore;													// 1=restore an earlier map
input do_commit;
input [MWIDTH-1:0] cmt;									// indicates register commit taking place
input [MWIDTH-1:0] freevals;						// indicates register commit taking place
input aregno_t [MWIDTH-1:0] arn;				// physical register number
input pregno_t [MWIDTH-1:0] prn;				// physical register number
input Qupls5_pkg::history_reg_map_t tags2free;				// freed physical register number
input Qupls5_pkg::reg_map2_t restore_map;	// map to restore
output Qupls5_pkg::reg_map2_t next_history_map;	// next version of map
output Qupls5_pkg::history_reg_map_t history_map;	// current working map

genvar g;
integer n1,n10;
Qupls5_pkg::history_reg_map_t history_map1;
Qupls5_pkg::history_reg_map_t history_map2;
reg [PREGS-1:0] hh;
cpu_types_pkg::pregno_t [AREGS-1:0] hprn;

/*
always_comb
begin
	next_history_map = history_map;
	next_history_map2 = history_map2;

	// Shift the physical register into a second spot.
	// Note that .regmap[] ahould be the same as the physical register at commit.
	// It is a little less logic just to use the physical register at commit,
	// rather than referencing .regmap[]
	// If freeing the same architectural register multiple times, only the last
	// is recorded.
	for (n10 = 0; n10 < $size(cmt); n10 = n10 + 1)
		if (cmt[n10]) begin
			next_history_map2.regmap[arn[n10]] = history_map.regmap[arn[n10]];
			next_history_map.regmap[arn[n10]] = prn[n10][GBIT:0];
		end

end
*/
generate begin : gHt
	for (g = 0; g < AREGS; g = g + 1) begin
		vtdl #(.WID($bits(pregno_t)), .DEP(16)) uvta1 (.clk(clk), .ce(
			(arn[0]==g && cmt[0])||
			(arn[1]==g && cmt[1])||
			(arn[2]==g && cmt[2])||
			(arn[3]==g && cmt[3])||
//			(tags2free[g] && do_commit)||
			rst
			),
			.a(TAP),
			.d((arn[0]==g && cmt[0]) ? prn[0] :
				(arn[1]==g && cmt[1]) ? prn[1] :
				(arn[2]==g && cmt[2]) ? prn[2] :
				(arn[3]==g && cmt[3]) ? prn[3] :
				10'd1023
			),
			.q(hprn[g])
		);
		always_comb
		begin
			history_map2.ma = {PREGS{1'b0}};
			if (hprn[g]!=10'h3ff)
				history_map2.ma[hprn[g]] = 1'b1;
		end
		always_ff @(posedge clk)
		if (rst)
			history_map1 <= {PREGS{1'b0}};
		else
			history_map1 <= history_map2;
		always_ff @(posedge clk)
		if (rst)
			history_map.ma <= {PREGS{1'b0}};
		else
			history_map.ma <= history_map2.ma & ~history_map1.ma;
	end
/*
	for (g = 0; g < PREGS; g = g + 1)
		vtdl #(.WID(1), .DEP(16)) uvtp1 (.clk(clk), .ce(
			(prn[0]==g && cmt[0])||
			(prn[1]==g && cmt[1])||
			(prn[2]==g && cmt[2])||
			(prn[3]==g && cmt[3])||
			(tags2free[g] && do_commit)||
			rst
			),
			.a(TAP),
			.d((prn[0]==g && cmt[0])||
				(prn[1]==g && cmt[1])||
				(prn[2]==g && cmt[2])||
				(prn[3]==g && cmt[3])
			),
			.q(history_map.ma[g])
		);
*/
end
endgenerate

/*
always_ff @(posedge clk)
if (rst) begin
	for (n1 = 0; n1 < DEP; n1 = n1 + 1)
		history_map_array[n1] <= {$bits(Qupls5_pkg::history_reg_map_t){1'b0}};
end
else begin
	if (restore)
		history_map_array[0] <= restore_map;
	else begin
		for (n10 = 0; n10 < $size(cmt); n10 = n10 + 1) begin
			if (cmt[n10]) begin
				for (n1 = 1; n1 < DEP; n1 = n1 + 1)
					history_map_array[n1].ma[prn[n10]] <= history_map_array[n1-1].ma[prn[n10]];
                history_map_array[0].ma[prn[n10]] <= 1'b1;
            end
			if (freevals[n10])
				history_map_array[0].ma[fprn[n10]] <= 1'b0;
		end
//		history_map <= next_history_map;
//		history_map2 <= next_history_map2;
	end
end
*/

endmodule

