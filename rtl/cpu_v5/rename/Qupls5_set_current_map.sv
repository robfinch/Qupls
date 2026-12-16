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

module Qupls5_set_current_map(rst, clk, en, restore, wr, arn, prn, is_move,
	next_prn, restore_map, next_current_map, current_map);
parameter MWIDTH = Qupls5_pkg::MWIDTH;
parameter NRENAME = MWIDTH*6;
parameter AREGS = Qupls5_pkg::AREGS;
parameter GBIT = 3;
input rst;
input clk;
input en;
input restore;													// 1=restore an earlier map
input [MWIDTH-1:0] wr;									// indicates register update taking place
input aregno_t [MWIDTH-1:0] arn;				// architectural register number
input pregno_t [MWIDTH-1:0] prn;				// physical register number
input [MWIDTH-1:0] is_move;							// TRUE if operation is a move
input pregno_t [NRENAME-1:0] next_prn;		// physical register of next Rs1
input Qupls5_pkg::reg_map2_t restore_map;	// map to restore
output Qupls5_pkg::reg_map2_t next_current_map;	// next version of map
output Qupls5_pkg::reg_map2_t current_map;	// current working map

integer n1,n10;

always_comb
begin
	next_current_map = current_map;

	// The branch instruction itself might need to update the checkpoint info.
	// Even if a checkpoint is being allocated, we want to record new maps.
	for (n10 = 0; n10 < $size(prn); n10 = n10 + 1)
		if (wr[n10]) begin
			if (is_move[n10])
				next_current_map.regmap[arn[n10]] = next_prn[n10*6+1][GBIT:0];
			else
				next_current_map.regmap[arn[n10]] = prn[n10][GBIT:0];
		end

end

always_ff @(posedge clk)
if (rst) begin
	// This is a big constant.
	// These registers are marked not available as rename at reset in the
	// name supplier. This prevents the CPU from naming a register the same
	// name as the default setup for an architectural register.
	// In SIM, r2 was renamed to p8 but p8 was also the initial setting for
	// r3. This caused the machine to hang waiting for a valid r3 which could
	// never happen because r2 used the same register.
	for (n1 = 0; n1 < AREGS; n1 = n1 + 1)
		current_map.regmap[n1] <= {n1[7:2],n1[1:0],2'b00};
end
else begin
	if (restore)
		current_map <= restore_map;
	else if (en)
		current_map <= next_current_map;
end

endmodule
