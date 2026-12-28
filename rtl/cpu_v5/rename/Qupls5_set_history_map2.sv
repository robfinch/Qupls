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

// 47050 LUTs
// ============================================================================

import const_pkg::*;
import Qupls5_pkg::*;

module Qupls5_set_history_map2(rst, clk, en, restore, cmt, prn, arn, freevals,
	do_commit, tags2free, next_history_map, history_map,
	backup, bcp, restore, rcp, stall);
parameter MWIDTH = Qupls5_pkg::MWIDTH;
parameter PREGS = Qupls5_pkg::PREGS;
parameter NCHECK = Qupls5_pkg::NCHECK;
parameter NRENAME = MWIDTH*6;
parameter GBIT = 3;
parameter DEP = 5;
parameter TAP = 1;
input rst;
input clk;
input en;
input backup;
input [$clog2(NCHECK)-1:0] bcp;
input restore;													// 1=restore an earlier map
input [$clog2(NCHECK)-1:0] rcp;
input do_commit;
input [MWIDTH-1:0] cmt;									// indicates register commit taking place
input [MWIDTH-1:0] freevals;						// indicates register commit taking place
input aregno_t [MWIDTH-1:0] arn;				// physical register number
input pregno_t [MWIDTH-1:0] prn;				// physical register number
input pregno_t [MWIDTH-1:0] tags2free;				// freed physical register number
output pregno_t [MWIDTH-1:0] next_history_map;	// next version of map
output pregno_t [MWIDTH-1:0] history_map;	// current working map
output reg stall;

genvar g,h;
integer j,n1;
pregno_t [MWIDTH-1:0] history_map1;
pregno_t [MWIDTH-1:0] history_map2;
cpu_types_pkg::pregndx_t [AREGS-1:0] hprn;
cpu_types_pkg::pregndx_t [AREGS-1:0] rhprn [0:NCHECK-1];

reg restore1,backup1;
reg [1:0] state;

always_ff @(posedge clk)
if (rst) begin
	state <= 2'd0;
	stall <= FALSE;
	backup1 <= FALSE;
end
else begin
	case(state)
	2'd0:
		begin
			stall <= FALSE;
			if (restore) begin
				stall <= TRUE;
				restore1 <= TRUE;
				state <= 2'd2;
			end
			else if (backup) begin
				stall <= TRUE;
				backup1 <= TRUE;
				state <= 2'd1;
			end
		end
	2'd1:
		begin
			backup1 <= FALSE;
			state <= 2'd0;
		end
	2'd2:
		begin
			restore1 <= FALSE;
			state <= 2'd0;
		end
	default:
		state <= 2'd0;
	endcase
end

// Shift the physical register into a second spot. A dynamic shift register
// is used to allow the tap point to be set. But there is really no need
// for more than a second shift.

generate begin : gHt
	// Place to store history for backup / restore
	for (h = 0; h < NCHECK; h = h + 1) begin
	for (g = 0; g < AREGS; g = g + 1) begin
		vtdl #(.WID($bits(pregndx_t)), .DEP(16)) uvtha1 (
			.clk(clk),
			.ce((backup|backup1) && bcp==h),
			.a(TAP),
			.d(hprn[g]),
			.q(rhprn[h][g])
		);
	end
	end
	
	for (g = 0; g < AREGS; g = g + 1) begin
		vtdl #(.WID($bits(pregndx_t)), .DEP(16)) uvta1 (.clk(clk), .ce(
			(arn[0]==g && cmt[0])||
			(arn[1]==g && cmt[1])||
			(arn[2]==g && cmt[2])||
			(arn[3]==g && cmt[3])||
//			(tags2free[g] && do_commit)||
			rst ||
			backup
			),
			.a(TAP),
			.d(
				(backup|backup1) ? hprn[g] :
				(restore|restore1) ? rhprn[rcp][g] :
				(arn[0]==g && cmt[0]) ? {VAL,prn[0][GBIT:0]} :
				(arn[1]==g && cmt[1]) ? {VAL,prn[1][GBIT:0]} :
				(arn[2]==g && cmt[2]) ? {VAL,prn[2][GBIT:0]} :
				(arn[3]==g && cmt[3]) ? {VAL,prn[3][GBIT:0]} :
				{INV,4'hF}
			),
			.q(hprn[g])
		);
		always_comb
		begin
			history_map2 = {4*$bits(pregno_t){1'b1}};
			j = 0;
			for (n1 = 0; n1 < AREGS; n1 = n1 + 1) begin
				if (hprn[g].v) begin
					history_map2[j] = {n1[$bits(aregno_t)-1:2],hprn[g].ndx};
					j = j + 1;
					if (j==MWIDTH)
						break;
				end
			end
		end
		always_ff @(posedge clk)
		if (rst)
			history_map1 <= {4*$bits(pregno_t){1'b1}};
		else
			history_map1 <= history_map2;
		always_ff @(posedge clk)
		if (rst)
			history_map <= {4*$bits(pregno_t){1'b1}};
		else
			history_map <= history_map2 | ~history_map1;
	end
end
endgenerate

endmodule
