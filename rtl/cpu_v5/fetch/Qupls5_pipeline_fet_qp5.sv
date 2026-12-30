// ============================================================================
//        __
//   \\__/ o\    (C) 2024-2026  Robert Finch, Waterloo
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
// 1050 LUTs / 1350 FFs / 
// ============================================================================

import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_pipeline_fet_qp5(rst, clk, en, ihit,
	irq_in_ic, irq_ic, irq_in_fet, irq_fet, irq_sn_ic, irq_sn_fet,
	pc_i, misspc, misspc_fet, uop_num_ic, uop_num_fet, flush_i,flush_fet,
	pc0_fet, pc1_fet, stomp_fet, kept_stream, ic_carry_mod,
	inject_cl, ic_line_i, inj_line_i, ic_line_fet, nmi_i, carry_mod_fet,
	excv_i, exc_i, excv_o, exc_o,
	ip_lo_i, ip_hi_i, ip_lo_o, ip_hi_o
);
input rst;
input clk;
input en;
input ihit;
input irq_ic;
output reg irq_fet;
input cpu_types_pkg::seqnum_t irq_sn_ic;
output cpu_types_pkg::seqnum_t irq_sn_fet;
input Qupls5_pkg::irq_info_packet_t irq_in_ic;
output Qupls5_pkg::irq_info_packet_t irq_in_fet;
input Qupls5_pkg::pc_address_ex_t pc_i;
input Qupls5_pkg::pc_address_ex_t misspc;
output Qupls5_pkg::pc_address_ex_t misspc_fet;
input [2:0] uop_num_ic;
output reg [2:0] uop_num_fet;
input flush_i;
output reg flush_fet;
output Qupls5_pkg::pc_address_ex_t pc0_fet;
output Qupls5_pkg::pc_address_ex_t pc1_fet;
input stomp_fet;
input pc_stream_t kept_stream;
input [31:0] ic_carry_mod;
input inject_cl;
input [1023:0] ic_line_i;
input [1023:0] inj_line_i;
output reg [1023:0] ic_line_fet;
input nmi_i;
output reg [31:0] carry_mod_fet;
input excv_i;
input Qupls5_pkg::cause_code_t exc_i;
output reg excv_o;
output Qupls5_pkg::cause_code_t exc_o;
input [63:0] ip_lo_i;
input [63:0] ip_hi_i;
output reg [63:0] ip_lo_o;
output reg [63:0] ip_hi_o;

Qupls5_pkg::pc_address_ex_t pc0_f;
Qupls5_pkg::pc_address_ex_t pc1_f;

always_comb
begin
 	pc0_f = pc_i;
end
always_comb 
begin
	pc1_f = pc0_f;
	pc1_f.cap.address = pc0_f.cap.address + 6'd4;
end

always_ff @(posedge clk)
if (rst) begin
	pc0_fet <= Qupls5_pkg::fnRstIP();
end
else begin
	if (en)
		pc0_fet <= pc_i;
end
always_ff @(posedge clk)
if (rst) begin
	pc1_fet <= Qupls5_pkg::fnRstIP();
	pc1_fet.cap.address <= Qupls5_pkg::RSTPC + 6'd4;
end
else begin
	if (en) begin
		pc1_fet <= pc_i;
		pc1_fet.cap.address <= pc1_f.cap.address;
	end
end

always_ff @(posedge clk)
if (rst) begin
	misspc_fet <= Qupls5_pkg::fnRstIP();
	misspc_fet.cap.address <= Qupls5_pkg::RSTPC;
end
else begin
	if (en)
		misspc_fet <= misspc;
end

reg en2;
always_comb
	en2 = !ihit || (stomp_fet && pc_i.stream!=kept_stream) || nmi_i || flush_i;

always_ff @(posedge clk)
if (rst)
	ic_line_fet <= {32{Qupls5_pkg::fnNopInsn()}};
else begin
//	if (en)
	begin//|inject_cl) begin
//		if (inject_cl)
//			ic_line_fet <= {{32{Qupls5_pkg::fnRibo(Qupls5_pkg::fnNopInsn())}},inj_line_i};
/*
		if (en2)
			ic_line_fet <= {32{fnNopInsn()}};
		else
*/
		if (en)
			ic_line_fet <= ic_line_i;
	end
end

always_ff @(posedge clk)
if (rst)
	carry_mod_fet <= 32'd0;
else begin
	if (en)
		carry_mod_fet <= ic_carry_mod;
end

always_ff @(posedge clk)
if (rst)
	uop_num_fet <= 3'd0;
else begin
	if (en)
		uop_num_fet <= uop_num_ic;
end

always_ff @(posedge clk)
if (rst)
	flush_fet <= 1'b0;
else begin
	if (en)
		flush_fet <= flush_i;
end

always_ff @(posedge clk)
if (rst)
	irq_in_fet <= 1'b0;
else begin
	if (en)
		irq_in_fet <= irq_in_ic;
end

always_ff @(posedge clk)
if (rst)
	irq_fet <= 1'b0;
else begin
	if (en)
		irq_fet <= irq_ic;
end

always_ff @(posedge clk)
if (rst)
	irq_sn_fet <= 8'd0;
else begin
	if (en)
		irq_sn_fet <= irq_sn_ic;
end

always_ff @(posedge clk)
if (rst) begin
	excv_o <= FALSE;
	exc_o <= Qupls5_pkg::FLT_NONE;
end
else begin
	if (en) begin
		excv_o <= excv_i;
		exc_o <= exc_i;
	end
end

always_ff @(posedge clk)
if (rst)
	ip_lo_o <= Qupls5_pkg::RSTPC;
else begin
	if (en)
		ip_lo_o <= ip_lo_i;
end

always_ff @(posedge clk)
if (rst)
	ip_hi_o <= Qupls5_pkg::RSTPC;
else begin
	if (en)
		ip_hi_o <= ip_hi_i;
end

endmodule
