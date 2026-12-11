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
// This pipe has a latency of five cycles.
// 3100 LUTs / 3600 FFs / 19 DSPs
// ============================================================================

import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_expipe23(rst, clk, clk3x, idle, stomp, rse_i, rse_o, rm,
	z, cptgt, o, flags_o, sto, ust, otag, we_o, done, exc,
	tlb_v, adr, adrv, agen_rse);
parameter QP5 = Qupls5_pkg::QP5;
parameter POW = Qupls5_pkg::POW;
parameter WID=Qupls5_pkg::SUPPORT_QUAD_PRECISION|Qupls5_pkg::SUPPORT_CAPABILITIES ? 128 : 64;
parameter PIPE = 3'd2;
parameter SUPPORT_IMUL = (PIPE==3'd2 && Qupls5_pkg::SUPPORT_IMUL2) || (PIPE==3'd3 && Qupls5_pkg::SUPPORT_IMUL3);
parameter SUPPORT_NNA = (PIPE==3'd2 && Qupls5_pkg::SUPPORT_NNA2) || (PIPE==3'd3 && Qupls5_pkg::SUPPORT_NNA3);
parameter SUPPORT_FRCPA = (PIPE==3'd2 && Qupls5_pkg::SUPPORT_FRCPA2) || (PIPE==3'd3 && Qupls5_pkg::SUPPORT_FRCPA3);
parameter SUPPORT_FMA = (PIPE==3'd2 && Qupls5_pkg::SUPPORT_FMA2) || (PIPE==3'd3 && Qupls5_pkg::SUPPORT_FMA3);
input rst;
input clk;
input clk3x;
input idle;
input Qupls5_pkg::rob_bitmask_t stomp;
input Qupls5_pkg::reservation_station_entry_t rse_i;
output Qupls5_pkg::reservation_station_entry_t rse_o;
input [2:0] rm;
input z;
input [WID-1:0] cptgt;
output reg [WID-1:0] o;
output flags_t flags_o;
output reg otag;
output reg [WID-1:0] sto;
output reg ust;
output reg [WID/8:0] we_o;
output reg done;
output Qupls5_pkg::cause_code_t exc;
input tlb_v;
output cpu_types_pkg::address_t adr;
output reg adrv;
output Qupls5_pkg::reservation_station_entry_t agen_rse;

integer n;
Qupls5_pkg::reservation_station_entry_t rse1,rse2,rse3,rse4,rse5;
Qupls5_pkg::operating_mode_t om;
Qupls5_pkg::memsz_t prc,prc5;
Qupls5_pkg::micro_op_t ir,ir5;
reg [WID-1:0] a;
reg [WID-1:0] b,bi;
reg [WID-1:0] c;
reg [WID-1:0] t;
reg [WID-1:0] s;
reg [WID-1:0] i;
aregno_t aRd_i;
reg [4:0] stomp_con;	// stomp conveyor
reg [WID/8:0] we,we1,we2;
wire [WID-1:0] alu_o64, alu_od, fma_o64, fma_o16, fma_o32;
wire [WID-1:0] imul_res;
wire [WID-1:0] alu_o;
wire [WID/8:0] alu_we;
wire [WID-1:0] alu_exc, alu_exc5;
reg [WID/8-1:0] exc_mask;
flags_t imul_flags, alu_flags;

cpu_types_pkg::address_t as, bs;
cpu_types_pkg::address_t res1;
reg [5:0] shift;

always_comb om = rse_i.om;
always_comb ir = rse_i.uop;
always_comb a = rse_i.arg[0].val;
always_comb b = rse_i.arg[1].val;
always_comb c = rse_i.arg[2].val;
always_comb t = rse_i.arg[4].val;
always_comb s = rse_i.arg[5].val;
always_comb i = rse_i.argI;
always_comb bi = rse_i.arg[1].val|rse_i.argI;
always_comb aRd_i = rse_i.aRd;
always_comb prc = rse_i.prc;

Qupls5_pkg::cause_code_t exc128,exc64;
reg [WID-1:0] o1;
wire [WID-1:0] o16, o32, o64, o128;
wire [WID-1:0] sto64;
wire [0:0] ust64;
wire [7:0] sr64, sr128;
reg done16, done32, done64, done128;
wire [WID-1:0] nna_o,nna_od,frcpa_o,frcpa_od;
genvar g,mm;

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

reg resv1;

always_ff @(posedge clk) 
	rse1 <= rse_i;
always_ff @(posedge clk)
	rse2 <= rse1;
always_ff @(posedge clk)
	rse3 <= rse2;
always_ff @(posedge clk)
	rse4 <= rse3;
always_ff @(posedge clk)
	rse5 <= rse4;

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

generate begin : gNNA
	if (SUPPORT_NNA) begin
		if (Qupls5_pkg::SUPPORT_PREC) begin
            nna_layer_flt unna1
            (
                .rst(rst),
                .clk(clk),
                .ir(ir),
                .a(a),
                .b(b),
                .o(nna_o)
            );
        end
		else if (WID==64)
			nna_layer_flt unna1
			(
				.rst(rst),
				.clk(clk),
				.ir(ir),
				.a(a),
				.b(b),
				.o(nna_o)
			);
		else
			assign nna_o = 64'd0;
	end
	else
		assign nna_o = 64'd0;
end
endgenerate

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

generate begin : gFRCPA
	if (SUPPORT_FRCPA) begin
		if (Qupls5_pkg::SUPPORT_PREC) begin
				fpRes64 ufrcpa1
				(
					.clk(clk),
					.ce(1'b1),
					.dc(1'b0),	// no divide checks
					.a(a),
					.b(b),
					.o(frcpa_o),
					.exact()
				);
		end
		else if (WID==64)
			fpRes64 ufrcpa1
			(
				.clk(clk),
				.ce(1'b1),
				.dc(1'b0),
				.a(a),
				.b(b),
				.o(frcpa_o),
				.exact()
			);
		else
			assign frcpa_o = 64'd0;
	end
	else
		assign frcpa_o = 64'd0;
end
endgenerate

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

Qupls5_meta_alu #(.PIPE(PIPE)) umalu1
(
	.rst(rst),
	.clk(clk),
	.rse_i(rse_i),
	.rse_o(),
	.lane(rse_i.uop.num),
	.cptgt(8'h00),
	.z(1'b0),
	.stomp(stomp),
	.qres(),
	.cs(),
	.csr(csr),
	.cpl(cpl),
	.canary(canary),
	.o(alu_o),
	.flags_o(alu_flags),
	.cp_o(),
	.we_o(alu_we),
	.exc(alu_exc),
	.fcu_rse_o(),
	.cr0(64'd0),
	.ic_irq(6'd0),
	.irq_sn(8'h00),
	.takb(),
	.adr()
);

generate begin : gPrec
if (Qupls5_pkg::SUPPORT_PREC) begin
		for (g = 0; g < WID/16; g = g + 1)
			if (PIPE==3'd3 || PIPE==3'd4)
			/*
			fpFMA16LN ufma16 (
				.clk(clk),
				.op(ir[30]),		// 0=add,1=sub c
				.rm(rse_i.rm),
				.a(a[g*16+15:g*16]),
				.b(b[g*16+15:g*16]),
				.c(c[g*16+15:g*16]),
				.o(fma_o16[g*16+15:g*16]),
				.inf(),
				.zero(), 
				.overflow(),
				.underflow(),
				.inexact()
			)
			*/
			;
			for (g = 0; g < WID/32; g = g + 1)
				if (PIPE==3'd3 || PIPE==3'd4)
				fpFMA32LN ufma32 (
					.clk(clk),
					.op(ir[30]),		// 0=add,1=sub c
					.rm(rse_i.rm),
					.a(a[g*32+31:g*32]),
					.b(b[g*32+31:g*32]),
					.c(c[g*32+31:g*32]),
					.o(fma_o32[g*32+31:g*32]),
					.inf(),
					.zero(), 
					.overflow(),
					.underflow(),
					.inexact()
				);
			for (g = 0; g < WID/64; g = g + 1)
				if (PIPE==3'd3 || PIPE==3'd4)
					fpFMA64LN ufma64 (
						.clk(clk),
						.op(ir[30]),		// 0=add,1=sub c
						.rm(rse_i.rm),
						.a(a[g*64+63:g*64]),
						.b(b[g*64+63:g*64]),
						.c(c[g*64+63:g*64]),
						.o(fma_o64[g*64+63:g*64]),
						.inf(),
						.zero(), 
						.overflow(),
						.underflow(),
						.inexact()
					);
end
else begin
	for (g = 0; g < WID/64; g = g + 1) begin
	if (PIPE==3'd3 || PIPE==3'd4)
	fpFMA64LN ufma64 (
		.clk(clk),
		.op(ir[30]),		// 0=add,1=sub c
		.rm(rse_i.rm),
		.a(a[g*64+63:g*64]),
		.b(b[g*64+63:g*64]),
		.c(c[g*64+63:g*64]),
		.o(fma_o64[g*64+63:g*64]),
		.inf(),
		.zero(), 
		.overflow(),
		.underflow(),
		.inexact()
	);
end
end
end
endgenerate

generate begin : gIMul
if ((Qupls5_pkg::SUPPORT_IMUL2 && PIPE==3'd2) || (Qupls5_pkg::SUPPORT_IMUL3 && PIPE==3'd3))
	Qupls5_meta_imul uimul0
	(
		.rst(irst),
		.clk(clk),
		.stomp(stomp),
		.rse_i(rse_i),
		.rse_o(),
		.lane(3'd0),
		.cptgt(cptgt),
		.z(imul0_predz),
		.o(imul_res),
		.flags_o(imul_flags),
		.we_o(),
		.mul_done()
	);
else begin
	assign imul0_res2 = {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};
	assign imul0_we = FALSE;
	assign imul0_res = value_zero;
	assign imul_flags = 8'h00;
end
end
endgenerate

delay4 #(.WID(WID)) udly1 (.clk(clk), .ce(1'b1), .i(alu_o), .o(alu_od));
delay4 #(.WID(WID)) udly9 (.clk(clk), .ce(1'b1), .i(alu_exc), .o(alu_exc5));
delay5 #(.WID($bits(Qupls5_pkg::micro_op_t))) udly3 (.clk(clk), .ce(1'b1), .i(ir), .o(ir5));
delay5 #(.WID($bits(Qupls5_pkg::memsz_t))) udly4 (.clk(clk), .ce(1'b1), .i(prc), .o(prc5));
delay5 #(.WID($bits(cpu_types_pkg::value_t))) udly5 (.clk(clk), .ce(1'b1), .i(nna_o), .o(nna_od));
delay3 #(.WID($bits(cpu_types_pkg::value_t))) udly6 (.clk(clk), .ce(1'b1), .i(frcpa_o), .o(frcpa_od));
delay5 #(.WID($bits(Qupls5_pkg::reservation_station_entry_t))) udly7 (.clk(clk), .ce(1'b1), .i(rse_i), .o(rse_o));


always_comb
begin
	flags_o = 8'h00;
		case(ir5.opcode)
		Qupls5_pkg::OP_PPC_MULLI:
			begin
				o1 = imul_res;
				flags_o = imul_flags;
			end
		Qupls5_pkg::OP_31:
			case(ir5.func)
			Qupls5_pkg::FN31_MULLW,
			Qupls5_pkg::FN31_MULHWU,
			Qupls5_pkg::FN31_MULHW:
				begin
					o1 = imul_res;
					flags_o = imul_flags;
				end
			default:
				begin
					o1 = alu_od;
					flags_o = alu_flags;
				end
			endcase
		Qupls5_pkg::OP_63:
			case(ir5.func)
			FN63_FRCPA:	o1 = frcpa_od;
			default:
				o1 = alu_od;
			endcase
		default:
		 begin
				o1 = alu_od;
				flags_o = alu_flags;
			end
		endcase
end

// Copy only the lanes specified in the mask to the target.

generate begin : gCptgt
	for (mm = 0; mm < WID/8; mm = mm + 1) begin
    always_comb
    	if (stomp_con[4]||rse5.uop.opcode==Qupls5_pkg::fnNop())
        o[mm*8+7:mm*8] = t[mm*8+7:mm*8];
//      else if (cptgt[mm])
//        o[mm*8+7:mm*8] = z ? 8'h00 : t[mm*8+7:mm*8];
      else
        o[mm*8+7:mm*8] = o1[mm*8+7:mm*8];
    end
end
endgenerate

delay5 #(.WID(WID/8+1)) udly8 (.clk(clk), .ce(1'b1), .i(we), .o(we2));

always_comb
	we = {9{rse_i.we}};

// Stomp conveyor belt.
always_ff @(posedge clk)
begin
	if (stomp[rse_i.rndx])
		stomp_con[0] <= 1'b1;
	else
		stomp_con[0] <= 1'b0;
	if (stomp[rse1.rndx])
		stomp_con[1] <= 1'b1;
	else
		stomp_con[1] <= stomp_con[0];
	if (stomp[rse2.rndx])
		stomp_con[2] <= 1'b1;
	else
		stomp_con[2] <= stomp_con[1];
	if (stomp[rse3.rndx])
		stomp_con[3] <= 1'b1;
	else
		stomp_con[3] <= stomp_con[2];
	if (stomp[rse4.rndx])
		stomp_con[4] <= 1'b1;
	else
		stomp_con[4] <= stomp_con[3];
end

// Do not allow exceptioned lanes to update the register file.
always_comb
	we_o = rse_o.v ? we2 & {1'b1,exc_mask} : 9'h000;

// Detect the first exception from the ALU.
always_comb
begin
	exc = Qupls5_pkg::FLT_NONE;
	exc_mask = {WID/8{1'b1}};
	for (n = WID-8; n >= 0; n = n - 8)
		if (Qupls5_pkg::cause_code_t'(alu_exc5 >> n) != Qupls5_pkg::FLT_NONE) begin
			exc = Qupls5_pkg::cause_code_t'(alu_exc5 >> n);
			exc_mask = ((32'd1 << (n >> 3)) - 32'd1);
		end
end

endmodule
