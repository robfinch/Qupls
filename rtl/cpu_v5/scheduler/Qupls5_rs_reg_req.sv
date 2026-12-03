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
// Desription:
// 		Request register reads for missing operands. Requests a maximum of four
// 		register reads per clock cycle. Cycles through the reservation station
// 		entries looking for missing operands.
// ============================================================================

import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_rs_reg_req(rst, clk, en, rse, req_pRn, req_pRnv);
parameter NRSE = 3;
input rst;
input clk;
input en;
// Reservation station entries to examine.
input Qupls5_pkg::reservation_station_entry_t [NRSE-1:0] rse;
// Output read request ports
output pregno_t [3:0] req_pRn;
output reg [3:0] req_pRnv;

Qupls5_pkg::reservation_station_entry_t [NRSE-1:0] rse_r;
pregno_t [3:0] req_pRnu;
reg [3:0] req_pRnuv;
reg [3:0] rot_rse;
reg [2:0] rot_arg;

integer jj,kk;

// Helper function, determine if a source is needed.
function fnSrc;
input Qupls5_pkg::micro_op_t op;
input [2:0] n;
begin
	case(n)
	3'd0:	fnSrc = op.src[0];
	3'd1:	fnSrc = op.src[1];
	3'd2:	fnSrc = op.src[2];
	3'd3:	fnSrc = op.src[4];
	3'd4:	fnSrc = op.src[3];
	3'd5:	fnSrc = op.src[5];
	default:	fnSrc = 1'b0;
	endcase
end
endfunction

// rse is heavily loaded and the timing of the register read request is on the
// critical path. rse is registered here as an aid to timing. It adds a clock 
// cycle to register lookup.

always_ff @(posedge clk)
	rse_r <= rse;

// Rotate selection of operands to fetch so that the same operands are not
// read every cycle. One RSE may be waiting for an arg, hopefully this will
// unblock other RSE's. The clock enable is externally driven by a random
// bit source. This is to prevent a pattern occurring such that one set of
// RSE's is always lowest priority.

always_ff @(posedge clk)
if (rst) begin
	rot_rse <= 4'd0;
	rot_arg <= 3'd0;
end
else begin
	if (en) begin
		rot_arg[2] <= ~rot_arg[2];
		if (rot_arg[2]) begin
			rot_rse <= rot_rse + 4'd1;
			if (rot_rse >= NRSE-1)
				rot_rse <= 4'd0;
		end
	end
end

// Request register reads for missing arguments. This uses a 12-entry window
// into the RSE's. Map up to 12 register numbers onto four output ports.

always_comb
begin
	kk = 0;
	req_pRnu[0] = 8'd0;
	req_pRnu[1] = 8'd0;
	req_pRnu[2] = 8'd0;
	req_pRnu[3] = 8'd0;
	req_pRnuv = 4'd0;
	begin
		for (jj = 0; jj < NRSE; jj = jj + 1) begin
			if (rse_r[(jj+rot_rse)%NRSE].busy) begin
				if (fnSrc(rse_r[(jj+rot_rse)%NRSE].uop,(rot_arg)%6)) begin
					if (!rse_r[(jj+rot_rse)%NRSE].arg[(rot_arg)%6].v && kk < 4) begin
						req_pRnu[kk] = rse_r[(jj+rot_rse)%NRSE].arg[(rot_arg)%6].pRn;
						req_pRnuv[kk] = VAL;
						kk = kk + 1;
					end
				end
				if (fnSrc(rse_r[(jj+rot_rse)%NRSE].uop,(rot_arg+2'd1)%6)) begin
					if (!rse_r[(jj+rot_rse)%NRSE].arg[(rot_arg+2'd1)%6].v && kk < 4) begin
						req_pRnu[kk] = rse_r[(jj+rot_rse)%NRSE].arg[(rot_arg+2'd1)%6].pRn;
						req_pRnuv[kk] = VAL;
						kk = kk + 1;
					end
				end
				if (fnSrc(rse_r[(jj+rot_rse)%NRSE].uop,(rot_arg+2'd2)%6)) begin
					if (!rse_r[(jj+rot_rse)%NRSE].arg[(rot_arg+2'd2)%6].v && kk < 4) begin
						req_pRnu[kk] = rse_r[(jj+rot_rse)%NRSE].arg[(rot_arg+2'd2)%6].pRn;
						req_pRnuv[kk] = VAL;
						kk = kk + 1;
					end
				end
				if (fnSrc(rse_r[(jj+rot_rse)%NRSE].uop,(rot_arg+2'd3)%6)) begin
					if (!rse_r[(jj+rot_rse)%NRSE].arg[(rot_arg+2'd3)%6].v && kk < 4) begin
						req_pRnu[kk] = rse_r[(jj+rot_rse)%NRSE].arg[(rot_arg+2'd3)%6].pRn;
						req_pRnuv[kk] = VAL;
						kk = kk + 1;
					end
				end
				if (fnSrc(rse_r[(jj+rot_rse)%NRSE].uop,(rot_arg+3'd4)%6)) begin
					if (!rse_r[(jj+rot_rse)%NRSE].arg[(rot_arg+3'd4)%6].v && kk < 4) begin
						req_pRnu[kk] = rse_r[(jj+rot_rse)%NRSE].arg[(rot_arg+3'd4)%6].pRn;
						req_pRnuv[kk] = VAL;
						kk = kk + 1;
					end
				end
				if (fnSrc(rse_r[(jj+rot_rse)%NRSE].uop,(rot_arg+3'd5)%6)) begin
					if (!rse_r[(jj+rot_rse)%NRSE].arg[(rot_arg+3'd5)%6].v && kk < 4) begin
						req_pRnu[kk] = rse_r[(jj+rot_rse)%NRSE].arg[(rot_arg+3'd5)%6].pRn;
						req_pRnuv[kk] = VAL;
						kk = kk + 1;
					end
				end
			end
	
			if (rse_r[(jj+rot_rse+4'd1)%NRSE].busy) begin
				if (fnSrc(rse_r[(jj+rot_rse+4'd1)%NRSE].uop,(rot_arg)%6)) begin
					if (!rse_r[(jj+rot_rse+4'd1)%NRSE].arg[(rot_arg)%6].v && kk < 4) begin
						req_pRnu[kk] = rse_r[(jj+rot_rse+4'd1)%NRSE].arg[(rot_arg)%6].pRn;
						req_pRnuv[kk] = VAL;
						kk = kk + 1;
					end
				end
				if (fnSrc(rse_r[(jj+rot_rse+4'd1)%NRSE].uop,(rot_arg+2'd1)%6)) begin
					if (!rse_r[(jj+rot_rse+4'd1)%NRSE].arg[(rot_arg+2'd1)%6].v && kk < 4) begin
						req_pRnu[kk] = rse_r[(jj+rot_rse+4'd1)%NRSE].arg[(rot_arg+2'd1)%6].pRn;
						req_pRnuv[kk] = VAL;
						kk = kk + 1;
					end
				end
				if (fnSrc(rse_r[(jj+rot_rse+4'd1)%NRSE].uop,(rot_arg+2'd2)%6)) begin
					if (!rse_r[(jj+rot_rse+4'd1)%NRSE].arg[(rot_arg+2'd2)%6].v && kk < 4) begin
						req_pRnu[kk] = rse_r[(jj+rot_rse+4'd1)%NRSE].arg[(rot_arg+2'd2)%6].pRn;
						req_pRnuv[kk] = VAL;
						kk = kk + 1;
					end
				end
				if (fnSrc(rse_r[(jj+rot_rse+4'd1)%NRSE].uop,(rot_arg+2'd3)%6)) begin
					if (!rse_r[(jj+rot_rse+4'd1)%NRSE].arg[(rot_arg+2'd3)%6].v && kk < 4) begin
						req_pRnu[kk] = rse_r[(jj+rot_rse+4'd1)%NRSE].arg[(rot_arg+2'd3)%6].pRn;
						req_pRnuv[kk] = VAL;
						kk = kk + 1;
					end
				end
				if (fnSrc(rse_r[(jj+rot_rse+4'd1)%NRSE].uop,(rot_arg+3'd4)%6)) begin
					if (!rse_r[(jj+rot_rse+4'd1)%NRSE].arg[(rot_arg+3'd4)%6].v && kk < 4) begin
						req_pRnu[kk] = rse_r[(jj+rot_rse+4'd1)%NRSE].arg[(rot_arg+3'd4)%6].pRn;
						req_pRnuv[kk] = VAL;
						kk = kk + 1;
					end
				end
				if (fnSrc(rse_r[(jj+rot_rse+4'd1)%NRSE].uop,(rot_arg+3'd5)%6)) begin
					if (!rse_r[(jj+rot_rse+4'd1)%NRSE].arg[(rot_arg+3'd5)%6].v && kk < 4) begin
						req_pRnu[kk] = rse_r[(jj+rot_rse+4'd1)%NRSE].arg[(rot_arg+3'd5)%6].pRn;
						req_pRnuv[kk] = VAL;
						kk = kk + 1;
					end
				end
			end
		end
	end
end

// Register the request signals.
always_ff @(posedge clk)
	req_pRn <= req_pRnu;

always_ff @(posedge clk)
	req_pRnv <= req_pRnuv;

endmodule
