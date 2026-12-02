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
// ============================================================================

import const_pkg::*;
import cpu_types_pkg::*;
import capability_pkg::*;
import Qupls5_pkg::*;


module Qupls5_meta_fcu(rst, clk, rse_i, rse_o, cr0, ic_irq, irq_sn, takb, res, we_o);
parameter WID = 64;
parameter SUPPORT_CAPABILITIES = Qupls5_pkg::SUPPORT_CAPABILITIES;
input rst;
input clk;
input Qupls5_pkg::reservation_station_entry_t rse_i;
output Qupls5_pkg::reservation_station_entry_t rse_o;
input Qupls5_pkg::status_reg_t cr0;
input [5:0] ic_irq;
input [7:0] irq_sn;
output takb;
output cpu_types_pkg::value_t res;
output reg [8:0] we_o;

reg [WID-1+8:0] a,a2;
reg [WID-1:0] b,b2;
reg [WID-1:0] c;
reg [WID-1:0] d,d2;
reg [WID-1:0] i;
reg [WID-1:0] t;
cpu_types_pkg::capability_high64_t ch, dh;
cpu_types_pkg::pc_address_t pc;
Qupls5_pkg::micro_op_t ir,ir2;
cpu_types_pkg::flags_t c_flags, d_flags;
reg [5:0] last_branchno;

always_comb ir = rse_i.uop;
always_comb a = {rse_i.arg[0].flags,rse_i.arg[0].val};
always_comb b = rse_i.arg[1].val;
always_comb c = rse_i.arg[2].val;
always_comb d = rse_i.arg[4].val;
always_comb c_flags = rse_i.arg[2].flags;
always_comb d_flags = rse_i.arg[4].flags;
always_comb t = rse_i.arg[3].val;
always_comb i = rse_i.argI;
always_comb pc = rse_i.pc.cap.offset;
always_comb ch = cpu_types_pkg::capability_high64_t'(c);
always_comb dh = cpu_types_pkg::capability_high64_t'(d);

// takb signal generation needs to be delayed a cycle.
always_ff @(posedge clk) ir2 <= ir;
always_ff @(posedge clk) a2 <= a;
always_ff @(posedge clk) b2 <= b;
always_ff @(posedge clk) d2 <= d;

Qupls5_meta_branch_eval ube1
(
	.rst(rst),
	.clk(clk),
	.instr(ir2),
	.a(a2),
	.b(b2),
	.c(d2),
	.takb(takb)
);

always_ff @(posedge clk)
	case(1'b1)
	rse_i.bsr:	res <= fnUcGetAddress(rse_i.pc.cap) + 4'd4;
	rse_i.jsr:	res <= rse_i.pc.cap.offset + 4'd4;
	rse_i.cjb:	res <= rse_i.pc.cap.offset + 4'd4;
	rse_i.ret:	res <= t + i;			// destination is Rd	(SP)
	default:	res <= value_zero;
	endcase

// Filter out branches
always_ff @(posedge clk)
if (rst) begin
	rse_o <= {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};
	last_branchno <= 6'd63;
end
else begin
	if (rse_i.fclass==3'd3 && rse_i.v && last_branchno != rse_i.laneno) begin
		last_branchno <= rse_i.laneno;
		rse_o <= rse_i;
		if (SUPPORT_CAPABILITIES && rse_i.cinvoke) begin
			if (~c_flags.cap|~d_flags.cap) begin
				rse_o.excv <= TRUE;
				rse_o.exc <= Qupls5_pkg::FLT_CTAG;
			end
			else if (fnIsReserved(ch) || fnIsReserved(dh)) begin
				rse_o.excv <= TRUE;
				rse_o.exc <= Qupls5_pkg::FLT_CSEAL;
			end
			else if (ch.otype != dh.otype) begin
				rse_o.excv <= TRUE;
				rse_o.exc <= Qupls5_pkg::FLT_CTYPE;
			end
			else if (~ch.perms[8]|~dh.perms[8]) begin
				rse_o.excv <= TRUE;
				rse_o.exc <= Qupls5_pkg::FLT_CPINVOKE;
			end
			else if (~ch.perms[1]|dh.perms[1]) begin
				rse_o.excv <= TRUE;
				rse_o.exc <= Qupls5_pkg::FLT_CPEXEC;
			end
			else if (a[0]) begin
				rse_o.excv <= TRUE;
				rse_o.exc <= Qupls5_pkg::FLT_CALGN;
			end 
		end
	end
	else
		rse_o <= {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};
end

always_ff @(posedge clk)
begin
	case(1'b1)
	rse_i.ret:	we_o <= {9{rse_i.we}};
	rse_i.bsr:	we_o <= {9{rse_i.we}};
	rse_i.jsr:	we_o <= {9{rse_i.we}};
	rse_i.cjb:	we_o <= {9{rse_i.we}};
	default:	we_o <= {9{FALSE}};
	endcase
end

endmodule

