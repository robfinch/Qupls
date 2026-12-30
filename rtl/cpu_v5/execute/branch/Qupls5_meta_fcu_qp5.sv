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


module Qupls5_meta_fcu_qp5(rst, clk, rse_i, rse_o, cr0, ic_irq, irq_sn, takb, res, we_o);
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

reg [WID-1+8:0] a;
reg [WID-1:0] b,bi;
reg [WID-1:0] c;
reg [WID-1:0] d;
reg [WID-1:0] i;
reg [WID-1:0] t;
cpu_types_pkg::capability_high64_t ch, dh;
cpu_types_pkg::pc_address_t pc;
Qupls5_pkg::micro_op_t ir;
cpu_types_pkg::flags_t c_flags, d_flags;
reg [9:0] smij_index;
reg [63:0] smij_tgt;

always_comb ir = rse_i.uop;
always_comb a = {rse_i.arg[0].flags,rse_i.arg[0].val};
always_comb b = rse_i.arg[1].val;
always_comb bi = rse_i.arg[1].val|rse_i.argI;
always_comb c = rse_i.arg[2].val;
always_comb d = rse_i.arg[4].val;
always_comb c_flags = rse_i.arg[2].flags;
always_comb d_flags = rse_i.arg[4].flags;
always_comb t = rse_i.arg[3].val;
always_comb i = rse_i.argI;
always_comb pc = rse_i.pc.cap.address;
always_comb ch = cpu_types_pkg::capability_high64_t'(c);
always_comb dh = cpu_types_pkg::capability_high64_t'(d);

always_comb begin
	smij_index = rse_i.uop.imm[5:0] * {4'd1 + rse_i.uop.imm[8:6]} + 10'd3;
	smij_index[1:0] = 2'b00;
end
always_comb begin smij_tgt = rse_i.pc.cap.address + smij_index; end

Qupls5_meta_branch_eval_qp5 ube1
(
	.rst(rst),
	.clk(clk),
	.instr(ir),
	.a(a),
	.b(b),
	.c(d),
	.irq(ic_irq > cr0.ipl && cr0.mie && irq_sn!=rse_i.irq_sn || ic_irq==6'd63),
	.takb(takb)
);

always_ff @(posedge clk)
	case(1'b1)
	rse_i.bsr:	res <= rse_i.uop.ip + 4'd4;
	rse_i.jsr:	res <= rse_i.uop.ip + 4'd4;
	rse_i.cjb:	res <= rse_i.uop.ip + 4'd4;
	rse_i.smij:	res <= smij_tgt + 4'd4;
	rse_i.ibcc:	res <= a + 2'd1;		// destination register is Rs1
	rse_i.dbcc:	res <= a - 2'd1;		// destination register is Rs1
	rse_i.ret:	res <= a + bi;			// destination is Rd	(SP)
	default:	res <= value_zero;
	endcase

// Filter out branches
always_ff @(posedge clk)
if (rst)
	rse_o <= {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};
else begin
	if (rse_i.fclass==3'd3) begin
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
	rse_i.ibcc:	we_o <= {9{rse_i.we}};
	rse_i.dbcc:	we_o <= {9{rse_i.we}};
	rse_i.ret:	we_o <= {9{rse_i.we}};
	rse_i.bsr:	we_o <= {9{rse_i.we}};
	rse_i.jsr:	we_o <= {9{rse_i.we}};
	rse_i.cjb:	we_o <= {9{rse_i.we}};
	default:	we_o <= {9{FALSE}};
	endcase
end

endmodule

