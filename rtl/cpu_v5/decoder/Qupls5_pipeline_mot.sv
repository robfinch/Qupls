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
// THI+S SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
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
// Micro-op Translation Stage
// Translate raw instructions to micro-ops.
// 4450 LUTs / 8200 FFs / 4 DSPs / 133 MHz
// 42000 LUTs / 76000 FFs / 
// 23600 LUTs / 30300 FFs / 0 DSPs / 230 MHz (4 uops/insn)
// ============================================================================

import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_pipeline_mot(rst, clk, en, en2, vcfg_num, vcfg_cat,
	stomp_trn, stomp_moq1, stomp_moq2, stomp_mot, branchmiss,
	cline_ext, cline_mot, uopc_invalidate, full, empty,
	pc_mot, branch_resolved, live_stream, pc_fet,
  pg_ext, pg_trn, pg_moq1, pg_moq2, pg_mot, pg_mot1,
  advance_ext, uop_buf, uop_mark, head);
parameter QP5 = Qupls5_pkg::QP5;
parameter POW = Qupls5_pkg::POW;
parameter MWIDTH = Qupls5_pkg::MWIDTH;
parameter MICROOPS_PER_INSTR = Qupls5_pkg::MICROOPS_PER_INSTR;
parameter MAX_MICROOPS = 8;
parameter COMB = 1;	// Use combo logic in the translate stage.
input rst;
input clk;
input en;
input en2;
input [63:0] vcfg_num;
input [63:0] vcfg_cat;
input branch_resolved;
input cpu_types_pkg::pc_stream_t live_stream;
output Qupls5_pkg::pc_address_ex_t pc_mot;
input branchmiss;
input uopc_invalidate;
input stomp_trn;
input stomp_moq1;
input stomp_moq2;
input stomp_mot;
input [1023:0] cline_ext;
output reg [1023:0] cline_mot = {1024{1'b0}};
input Qupls5_pkg::pc_address_ex_t pc_fet;
input Qupls5_pkg::pipeline_group_reg_t pg_ext;
output Qupls5_pkg::pipeline_group_reg_t pg_trn;
output Qupls5_pkg::pipeline_group_reg_t pg_moq1;
output Qupls5_pkg::pipeline_group_reg_t pg_moq2;
output Qupls5_pkg::pipeline_group_reg_t pg_mot;
output Qupls5_pkg::pipeline_group_reg_t pg_mot1;
output reg advance_ext;
output Qupls5_pkg::micro_op_t [MAX_MICROOPS-1:0] uop_buf;
output [2:0] uop_mark [0:MAX_MICROOPS-1];
output [3:0] head [0:MWIDTH-1];
output empty;
output full;

integer n1,n2;
genvar g;
wire rd_more,next_rd_more;
reg [1023:0] cline_mot1 = {1024{1'b0}};
reg [5:0] uop_count [0:MWIDTH-1];
Qupls5_pkg::micro_op_t [MICROOPS_PER_INSTR-1:0] uop [MWIDTH-1:0];
Qupls5_pkg::pipeline_group_reg_t [MWIDTH-1:0] pg_trn2;
reg [7:0] last_seqnum;

/*{
generate begin : gComb
	if (FALSE & COMB) begin
		always_comb
			cline_mot = cline_ext;

		always_comb
		begin
			pg_mot = pg_ext;
			if (stomp)
				pg_mot.hdr.v = INV;
			foreach (pg_mot.pr[n1])
				if (stomp)
					pg_mot.pr[n1].v = INV;
		end
	end
	else begin
*/
		always_ff @(posedge clk)
			if (en) cline_mot1 <= cline_ext;
		always_ff @(posedge clk)
			if (en2) cline_mot <= cline_mot1;

		always_ff @(posedge clk)
			pc_mot <= pg_moq2.hdr.ip;

		always_ff @(posedge clk)
		if (rst) begin
			pg_mot <= {$bits(Qupls5_pkg::pipeline_group_reg_t){1'b0}};
			foreach(pg_mot.pr[n1]) begin
				pg_mot.pr[n1] <= fnROBNop();
			end
			last_seqnum <= 8'h00;
		end
		else if (en2) begin
			last_seqnum <= pg_moq2.hdr.sn;
			pg_mot <= pg_moq2;
			if (stomp_mot)
				pg_mot.hdr.v <= INV;
			foreach (pg_mot.pr[n1]) begin
				pg_mot.pr[n1].op.v <= VAL;
				/*
				if (stomp_mot) begin
					pg_mot.pr[n1].op.v <= INV;
					pg_mot.pr[n1].done <= 2'b11;
				end
				*/
				/*
				// If there are no more micro-ops available, feed NOPs into the pipe.
				if (uoc_miss) begin
					pg_mot.pr[n1].op.v <= INV;
					pg_mot.pr[n1].op.uop.opcode=Qupls5_pkg::fnNop();
					pg_mot.pr[n1].op.uop.lead = TRUE;
					pg_mot.pr[n1].op.uop.last = TRUE;
					pg_mot.pr[n1].done <= 2'b11;
				end
				else
				*/
				begin
					if (branch_resolved) begin
						if (pg_moq2.pr[n1].op.uop.stream.thread==live_stream.thread && pg_moq2.pr[n1].op.uop.stream.stream != live_stream.stream) begin
							pg_mot.pr[n1].op.v <= INV;
							pg_mot.pr[n1].done <= 2'b11;
						end
					end
				end
			end
		end
//end
//endgenerate

reg [63:0] vlen;
reg [63:0] velsz;

always_comb vlen = {
	vcfg_cat[39:32],
	vcfg_cat[23:16],
	vcfg_cat[7:0],
	vcfg_num[39:32],
	vcfg_num[23:16],
	vcfg_num[7:0]
};

always_comb velsz = {
	vcfg_cat[47:40],
	vcfg_cat[31:24],
	vcfg_cat[15:8],
	vcfg_num[47:40],
	vcfg_num[31:24],
	vcfg_num[15:8]
};

generate begin : gMicroopMem
	for (g = 0; g < MWIDTH; g = g + 1)
	if (QP5)
Qupls5_microop_mem_qp5 #(
	.COMB(COMB),
	.MICROOPS_PER_INSTR(MICROOPS_PER_INSTR),
	.WHICH(g)
) uuop1
(
	.rst(rst),
  .clk(clk),
  .en(en),
	.om(pg_ext.pr[g].op.om),
	.ir(pg_ext.pr[g].op.uop),
	.num(5'd0),
	.vlen_i(vlen),
	.velsz_i(velsz), 
	.carry_reg(8'd0),
	.carry_out(1'b0),
	.carry_in(1'b0),
	.count(uop_count[g]),
	.uop(uop[g]),
	.thread(pg_ext.pr[g].op.uop.stream.thread),
	.stomp(stomp_trn),
  .pg_ext(pg_ext),
	.pg_trn(pg_trn2[g]),
	.live_stream(live_stream),
	.branch_resolved(branch_resolved)
);
	else
Qupls5_microop_mem #(
	.COMB(COMB),
	.MICROOPS_PER_INSTR(MICROOPS_PER_INSTR),
	.WHICH(g)
) uuop1
(
	.rst(rst),
  .clk(clk),
  .en(en),
	.om(pg_ext.pr[g].op.om),
	.ir(pg_ext.pr[g].op.uop),
	.num(5'd0),
	.vlen_i(vlen),
	.velsz_i(velsz), 
	.carry_reg(8'd0),
	.carry_out(1'b0),
	.carry_in(1'b0),
	.count(uop_count[g]),
	.uop(uop[g]),
	.thread(pg_ext.pr[g].op.uop.stream.thread),
	.stomp(stomp_trn),
  .pg_ext(pg_ext),
	.pg_trn(pg_trn2[g]),
	.live_stream(live_stream),
	.branch_resolved(branch_resolved)
);
end
endgenerate

always_ff @(posedge clk)
if (en) begin
	for (n1 = 0; n1 < MWIDTH; n1 = n1 + 1)
		if (pg_ext.pr[n1].op.uop.ip==64'd0)
			;//$finish;
	for (n1 = 0; n1 < MWIDTH; n1 = n1 + 1)
	for (n2 = 0; n2 < MICROOPS_PER_INSTR; n2 = n2 + 1)
		if (uop[n1][n2].ip==64'd0)
			;//$finish;
		
end

Qupls5_micro_op_fifo #(.MICROOPS_PER_INSTR(MICROOPS_PER_INSTR)) umoc1
(
	.rst(rst),
	.clk(clk),
	.wr_en(en),
	.rd_en(en2),
	.full(full),
	.empty(empty),
	.uop(uop),
	.uop_count(uop_count),
	.stomp_moq2(stomp_moq2),
	.pc_fet(pc_fet),
	.pg_trn(pg_trn2[0]),
	.pg_moq2(pg_moq2),
	.live_stream(live_stream),
	.branch_resolved(branch_resolved),
	.invalidate(uopc_invalidate),
	.branchmiss(branchmiss)
);

assign rd_more = ~full;

/*
Qupls5_micro_op_queue3 #(.MICROOPS_PER_INSTR(MICROOPS_PER_INSTR)) umoq1
(
	.rst(rst),
	.clk(clk),
	.en(en),
	.en2(en2),
	.rd_more(rd_more),
	.uop(uop),
	.uop_count(uop_count),
	.uop_buf(uop_buf),
	.uop_mark(uop_mark),
	.head(head),
	.stomp_moq1(stomp_moq1),
	.stomp_moq2(stomp_moq2),
	.pg_trn(pg_trn),
	.pg_moq1(pg_moq1),
	.pg_moq2(pg_moq2),
	.live_stream(live_stream),
	.branch_resolved(branch_resolved)
);
*/

// rd_more just pulses for a single cycle.
// We want to hold onto the rd_more signal until the extract stage advances.
// The extract stage should only advance if the next stage is ready to
// advance too.

reg did_rd_more;
always_ff @(posedge clk)
if (rst)
	did_rd_more <= FALSE;
else begin
	if (rd_more)
		did_rd_more <= TRUE;
	if (en)
		did_rd_more <= FALSE;
end

endmodule
