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
// Sequencer to update checkpoint memory. Currently only a single checkpoint
// may be handled per clock cycle. If there is more than one then stalls will
// result.
// ============================================================================

import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_reg_map_sm(rst, clk, alloc_chkpt, cndx,
	rmr_alloc_chkpt, rmr_cndx, stall);
input rst;
input clk;
input [3:0] alloc_chkpt;
input checkpt_ndx_t [3:0] cndx;
output reg rmr_alloc_chkpt;
output checkpt_ndx_t rmr_cndx;
output reg stall;

reg [2:0] chkpt_state, next_chkpt_state;
always_comb
begin
	rmr_alloc_chkpt = FALSE;
	rmr_cndx = 5'd0;
	next_chkpt_state = 3'd0;
	stall = FALSE;
	case(chkpt_state)
	3'd0:
		begin
			if (alloc_chkpt[0]) begin
				rmr_cndx = cndx[0];
				rmr_alloc_chkpt = alloc_chkpt[0];
				if (alloc_chkpt[1])
					next_chkpt_state = 3'd1;
			end
			else if (alloc_chkpt[1]) begin
				rmr_cndx = cndx[1];
				rmr_alloc_chkpt = alloc_chkpt[1];
				if (alloc_chkpt[2])
					next_chkpt_state = 3'd2;
			end
			else if (alloc_chkpt[2]) begin
				rmr_cndx = cndx[2];
				rmr_alloc_chkpt = alloc_chkpt[2];
				if (alloc_chkpt[3])
					next_chkpt_state = 3'd3;
			end
			else if (alloc_chkpt[3]) begin
				rmr_cndx = cndx[3];
				rmr_alloc_chkpt = alloc_chkpt[3];
			end
		end
	3'd1:
		begin
			stall = TRUE;
			if (alloc_chkpt[1]) begin
				rmr_cndx = cndx[1];
				rmr_alloc_chkpt = alloc_chkpt[1];
				if (alloc_chkpt[2])
					next_chkpt_state = 3'd2;
			end
			else if (alloc_chkpt[2]) begin
				rmr_cndx = cndx[2];
				rmr_alloc_chkpt = alloc_chkpt[2];
				if (alloc_chkpt[3])
					next_chkpt_state = 3'd3;
			end
			else if (alloc_chkpt[3]) begin
				rmr_cndx = cndx[3];
				rmr_alloc_chkpt = alloc_chkpt[3];
			end
		end
	3'd2:
		begin
			stall = TRUE;
			if (alloc_chkpt[2]) begin
				rmr_cndx = cndx[2];
				rmr_alloc_chkpt = alloc_chkpt[2];
				if (alloc_chkpt[3])
					next_chkpt_state = 3'd3;
			end
			else if (alloc_chkpt[3]) begin
				rmr_cndx = cndx[3];
				rmr_alloc_chkpt = alloc_chkpt[3];
			end
		end
	3'd3:
		begin
			stall = TRUE;
			rmr_cndx = cndx[3];
			rmr_alloc_chkpt = alloc_chkpt[3];
		end
	default:
		next_chkpt_state = 3'd0;
	endcase
end

always_ff @(posedge clk)
if (rst)
	chkpt_state <= 3'd0;
else begin
	chkpt_state <= next_chkpt_state;
end

endmodule
