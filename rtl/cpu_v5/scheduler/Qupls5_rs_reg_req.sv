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
parameter NOPER = 6;
parameter NREG_REQ = 4;
input rst;
input clk;
input en;
// Reservation station entries to examine.
input Qupls5_pkg::reservation_station_entry_t [NRSE-1:0] rse;
// Output read request ports
output cpu_types_pkg::pregno_t [NREG_REQ-1:0] req_pRn;
output [NREG_REQ-1:0] req_pRnv;

// Variables
wire [NOPER-1:0] oper_needed [0:NRSE-1];

// rse is heavily loaded and the timing of the register read request is on the
// critical path. rse is registered here as an aid to timing. It adds a clock 
// cycle to register lookup.
/*
always_ff @(posedge clk)
if (rst)
	rse_r <= {NRSE{$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}}};
else
	rse_r <= rse;
*/

// Rotate selection of operands to fetch so that the same operands are not
// read every cycle. One RSE may be waiting for an arg, hopefully this will
// unblock other RSE's. The clock enable is externally driven by a random
// bit source. This is to prevent a pattern occurring such that one set of
// RSE's is always lowest priority.
/*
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
*/

mod_oper_needed #(.NRSE(NRSE), .NOPER(NOPER)) uon1
(
	.rst(rst),
	.clk(clk),
	.rse(rse),
	.oper_needed(oper_needed)
);

mod_set_reg_req #(.NRSE(NRSE), .NOPER(NOPER), .NREG_REQ(NREG_REQ)) usrr1
(
	.rst(rst),
	.clk(clk),
	.oper_needed(oper_needed),
	.rse(rse),
	.req_pRn(req_pRn),
	.req_pRnv(req_pRnv)
);

endmodule

// Compute which operands are needed.

module mod_oper_needed(rst,clk,rse,oper_needed);
parameter NRSE = 3;
parameter NOPER = 6;
input rst;
input clk;
input Qupls5_pkg::reservation_station_entry_t [NRSE-1:0] rse;
output reg [NOPER-1:0] oper_needed [0:NRSE-1];

integer jj,pp;

// This is just wires. No need to register.
always_comb
begin
	for (jj = 0; jj < NRSE; jj = jj + 1) begin
		for (pp = 0; pp < 6; pp = pp + 1)
			oper_needed[jj][pp] = rse[jj].arg[pp].v;	//0=needed
	end
end

endmodule

// Request register reads for missing arguments. This uses a 12-entry window
// into the RSE's. Map up to 12 register numbers onto four output ports.

module mod_set_reg_req(rst, clk, oper_needed, rse, req_pRn, req_pRnv);
parameter NRSE = 3;
parameter NOPER = 6;
parameter NREG_REQ = 4;
input rst;
input clk;
input [NOPER-1:0] oper_needed [0:NRSE-1];
input Qupls5_pkg::reservation_station_entry_t [NRSE-1:0] rse;
output pregno_t [NREG_REQ-1:0] req_pRn;
output reg [NREG_REQ-1:0] req_pRnv;

reg [3:0] jj;
reg [2:0] col [0:NRSE-1];
reg [2:0] col2 [0:NRSE-1];
genvar g;

generate begin : gOpr
	for (g = 0; g < NRSE; g = g + 1) begin
		ffz6 uffo1 (.i(oper_needed[g]), .o(col[g]));
		ffz6 uffo2 (.i(oper_needed[g] & ~(8'd1 << col[g])), .o(col2[g]));
	end
end
endgenerate

always_ff @(posedge clk)
if (rst) begin
	for (jj = 0; jj < NREG_REQ; jj = jj + 1)
		req_pRn[jj] <= 10'd0;
	req_pRnv <= 4'b00;
end
else begin
	for (jj = 0; jj < NRSE; jj = jj + 1) begin
		if (col[jj] < NOPER) begin
			req_pRn[jj%2] <= rse[jj].arg[col[jj]].pRn;
			req_pRnv[jj%2] <= !rse[jj].arg[col[jj]].v;
		end
	end
	for (jj = 0; jj < NRSE; jj = jj + 1) begin
		if (col2[jj] < NOPER) begin
			req_pRn[(jj%2)+2] <= rse[jj].arg[col2[jj]].pRn;
			req_pRnv[(jj%2)+2] <= !rse[jj].arg[col2[jj]].v;
		end
	end
end

endmodule
