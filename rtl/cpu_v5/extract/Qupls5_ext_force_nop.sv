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
// 20 LUTs / 2 FFs
// ============================================================================

import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_ext_force_nop(rst, clk, en, chgflow, uop, nop, prev_nop);
input rst;
input clk;
input en;
input chgflow;
input Qupls5_pkg::micro_op_t [3:0] uop;
output reg [5:0] nop;
output reg [1:0] prev_nop;

task tNop;
input integer n;
input Qupls5_pkg::micro_op_t [3:0] uop;
input [6:0] nopi;
output [6:0] nopo;
begin
	nopo = nopi;
	case(uop[n].opcode)
	// Conditional branches
	Qupls5_pkg::OP_BCC,
	Qupls5_pkg::OP_BCCU,
	Qupls5_pkg::OP_FBCC:
		if (uop[n].x)
			nopo[n+1] = TRUE;
	// Loads and stores
	Qupls5_pkg::OP_LOADA,
	Qupls5_pkg::OP_LOADI,
	Qupls5_pkg::OP_LOAD0,
	Qupls5_pkg::OP_LOAD1,
	Qupls5_pkg::OP_LOAD2,
	Qupls5_pkg::OP_LOAD3,
	Qupls5_pkg::OP_LOADZ0,
	Qupls5_pkg::OP_LOADZ1,
	Qupls5_pkg::OP_LOADZ2,
	Qupls5_pkg::OP_LOADZ3,
	Qupls5_pkg::OP_STORE0,
	Qupls5_pkg::OP_STORE1,
	Qupls5_pkg::OP_STORE2,
	Qupls5_pkg::OP_STORE3,
	Qupls5_pkg::OP_LDIP,
	Qupls5_pkg::OP_STIP:
		if (uop[n].x) begin
			nopo[n+1] = TRUE;
			if (uop[n].o)
				nopo[n+2] = TRUE;
		end
	// Register-register
	default:
		case({uop[n].x,uop[n].o})
		2'd2:	nopo[n+1] = TRUE;
		2'd3:	begin nopo[n+1] = TRUE; nopo[n+2] = TRUE; end
		default:	;
		endcase
	endcase
end
endtask

always_comb
begin
	nop[1:0] = prev_nop;
	nop[5:2] = 4'd0;

	// Determine where the NOPs are.
	if (prev_nop[0] & prev_nop[1]) begin
		tNop(2,uop,nop,nop);
		if (!nop[3])
			tNop(3,uop,nop,nop);
	end

	else if (prev_nop[0]) begin
		tNop(1,uop,nop,nop);
		if (!nop[2])
			tNop(2,uop,nop,nop);
		if (!nop[3])
			tNop(3,uop,nop,nop);
	end

	else if (prev_nop[1]) begin
		tNop(2,uop,nop,nop);
		if (!nop[3])
			tNop(3,uop,nop,nop);
	end

	else begin
		if (!nop[0])
			tNop(0,uop,nop,nop);
		if (!nop[1])
			tNop(1,uop,nop,nop);
		if (!nop[2])
			tNop(2,uop,nop,nop);
		if (!nop[3])
			tNop(3,uop,nop,nop);
	end
end

always_ff @(posedge clk)
if (rst)
	prev_nop <= 2'b00;
else begin
	if (en) begin
		if (chgflow)
			prev_nop <= 2'b00;
		else
			prev_nop <= nop[5:4];
	end
end

endmodule

