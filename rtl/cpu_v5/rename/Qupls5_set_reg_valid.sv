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
// ============================================================================

import const_pkg::*;
import Qupls5_pkg::*;


module Qupls5_set_reg_valid(rst, clk, en, restore, bo_wr, bo_nreg,
	cmtav, cmtap, wrport_v, wrport_Rt, wr, prn,
	regvalid_ram, reg_valid, stall);
parameter MWIDTH = Qupls5_pkg::MWIDTH;
input rst;
input clk;
input en;
input restore;
input bo_wr;
input pregno_t bo_nreg;
input [MWIDTH-1:0] cmtav;
input pregno_t [MWIDTH-1:0] cmtap;
input [3:0] wrport_v;
input pregno_t [3:0] wrport_Rt;
input [MWIDTH-1:0] wr;
input pregno_t [MWIDTH-1:0] prn;
input [PREGS-1:0] regvalid_ram;
output reg [PREGS-1:0] reg_valid;
output reg stall;

integer n14;
wire [3:0] wrport_v2;
pregno_t [3:0] wrport_Rt2;

// It takes three clocks to do a register read, so we do not want the valid 
// bit setting to register as true for three clock cycles after the register
// is updated.
delay2 #(4) udly1 (.clk(clk), .ce(1'b1), .i(wrport_v), .o(wrport_v2));
delay2 #($bits(pregno_t)*4) udly2 (.clk(clk), .ce(1'b1), .i(wrport_Rt), .o(wrport_Rt2));

always_ff @(posedge clk)
if (rst) begin
	reg_valid <= {Qupls5_pkg::PREGS{1'b1}};
	stall <= FALSE;
end
else begin

`ifndef SYNTHESIS
	foreach (wrport_v[n14])
		foreach (wr[n15])
			if (wrport_v[n14] && wrport_Rt[n14]==prn[n15] && wr[n15]) begin
				$display("Qupls5: RAT: marking register %d valid and invalid at the same time.", prn[n15]);
//				$finish;
			end
`endif

	if (restore)
		reg_valid <= regvalid_ram;
	else begin

		if (bo_wr)
			reg_valid[bo_nreg] <= VAL;

		// If there is a ready result from the execute stage, the register file is
		// updated, so mark the register valid.
		foreach (wrport_v2[n14]) begin
			if (wrport_v2[n14]) begin
				reg_valid[wrport_Rt2[n14]] <= VAL;
			end
    end

		/* Debugging aid: at commit time we know the register must be valid.
		foreach (cmtav[n14])
			if (cmtav[n14])
				reg_valid[cmtap[n14]] <= VAL;
		*/

		// If the instruction targets a physical register, mark it invalid.
		// Note that prn and wrport_Rt in theory cannot be the same register.
		if (en) begin
			foreach (wr[n14]) begin
				if (wr[n14]) begin
          reg_valid[prn[n14]] <= INV;
        end
			end
		end
		
	end
end

endmodule
