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

module Qupls5_set_history_map(rst, clk, en, restore, cmt, arn, prn,
	restore_map, next_history_map, history_map_array);
parameter MWIDTH = Qupls5_pkg::MWIDTH;
parameter NRENAME = MWIDTH*6;
parameter GBIT = 3;
input rst;
input clk;
input en;
input restore;													// 1=restore an earlier map
input [MWIDTH-1:0] cmt;									// indicates register commit taking place
input aregno_t [MWIDTH-1:0] arn;				// architectural register number
input pregno_t [MWIDTH-1:0] prn;				// physical register number
input Qupls5_pkg::reg_map2_t restore_map;	// map to restore
output Qupls5_pkg::reg_map2_t next_history_map;	// next version of map
output Qupls5_pkg::reg_map2_t [0:15] history_map_array;	// current working map

integer n1,n10;
Qupls5_pkg::reg_map2_t next_history_map2;	// next version of map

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
always_ff @(posedge clk)
if (rst) begin
	for (n1 = 0; n1 < 16; n1 = n1 + 1)
		history_map_array[n1] <= {$bits(Qupls5_pkg::reg_map2_t){1'b0}};
end
else begin
	if (restore)
		history_map_array[0] <= restore_map;
	else begin
		for (n10 = 0; n10 < $size(cmt); n10 = n10 + 1)
			if (cmt[n10]) begin
				for (n1 = 1; n1 < 16; n1 = n1 + 1) begin
					history_map_array[n1].regmap[arn[n10]] <= history_map_array[n1-1].regmap[arn[n10]];
					history_map_array[0].regmap[arn[n10]] <= prn[n10][GBIT:0];
				end
			end
//		history_map <= next_history_map;
//		history_map2 <= next_history_map2;
	end
end

endmodule

