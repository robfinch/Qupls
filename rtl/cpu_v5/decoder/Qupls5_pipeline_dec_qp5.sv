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
// 7700 LUTs / 8800 FFs / 0 DSPs (210 MHz) 
// ============================================================================

import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_pipeline_dec_qp5(rst, clk, en, regFPCSR,
	branch_resolved, live_stream,
	cr0, uop_num,
	bo_wr, bo_preg,
	stomp_dec, stomp_ext, kept_stream, pg_mot,
	pg_dec,
	dec_stall, ren_rst_busy,
	predicted_correctly_o, new_address_o,
	uop_buf, uop_mark, uop_head
);
parameter MWIDTH = Qupls5_pkg::MWIDTH;		// Machine width, under construction
parameter THREADS = Qupls5_pkg::THREADS;
parameter MAX_MICROOPS = 8;
parameter MICROOPS_PER_INSTR = 16;
parameter SUPPORT_ATOM = Qupls5_pkg::SUPPORT_ATOM;
parameter SUPPORT_CARRY = Qupls5_pkg::SUPPORT_CARRY;
parameter SUPPORT_VMASK = Qupls5_pkg::SUPPORT_VMASK;
parameter SUPPORT_PRED = Qupls5_pkg::SUPPORT_PRED;
input rst;
input clk;
input en;
input aregno_t regFPCSR;
input Qupls5_pkg::status_reg_t cr0;
input [4:0] uop_num;
input stomp_dec;
input stomp_ext;
input pc_stream_t kept_stream;
input pc_stream_t live_stream;
input Qupls5_pkg::pipeline_group_reg_t pg_mot;
input bo_wr;
input pregno_t bo_preg;
input branch_resolved;
output Qupls5_pkg::pipeline_group_reg_t pg_dec;
output reg dec_stall;
output ren_rst_busy;
output reg predicted_correctly_o;
output reg [63:0] new_address_o;
input Qupls5_pkg::micro_op_t [MAX_MICROOPS-1:0] uop_buf;
input [2:0] uop_mark [0:MAX_MICROOPS-1];
input [3:0] uop_head [0:MWIDTH-1];

genvar g;
integer n1,n2,n3,n4,n5,n6,n7,n8,n9,n10,n11,n12,n13,n14,n15;
Qupls5_pkg::pipeline_group_reg_t pg_ext_r;
reg [31:0] carry_mod_i;
reg [31:0] carry_mod_o;
reg [3:0] atom_count_i;
reg [3:0] atom_count_o;
reg [15:0] pred_mask_i;
reg [15:0] pred_mask_o;
reg [4:0] pred_no_i;
reg [4:0] pred_no_o;
reg [7:0] vect_mask_i;
reg [7:0] vect_mask_o;
reg [8:0] Vm_i;
reg [8:0] Vm_o;
reg pfx3_i,pfx3_o;
reg [2:0] pfx3_cnt,pfx3_cnt_o, pfx3_cnt_i;
reg [31:0] pfx3_payload,pfx3_payload_i,pfx3_payload_o;
reg hwi_ignore;
Qupls5_pkg::regs_t fregs_i;
Qupls5_pkg::regs_t fregs_o;
Qupls5_pkg::pipeline_group_reg_t pg_dec1,pg_dec2,pg_dec3,pg_dec4;
reg p_override, p_overrided;
reg [63:0] br_tgt [0:3];
reg [2:0] override_pos;
reg [THREADS-1:0] seek,seeking;
Qupls5_pkg::pc_address_ex_t [THREADS-1:0] seek_address;

always @(posedge clk)
if (rst)
	carry_mod_i <= 32'h0;
else begin
	if (en)
		carry_mod_i <= carry_mod_o;
end
always @(posedge clk)
if (rst)
	atom_count_i <= 4'd0;
else begin
	if (en)
		atom_count_i <= atom_count_o;
end
always @(posedge clk)
if (rst)
	pred_mask_i <= 12'h000;
else begin
	if (en)
		pred_mask_i <= pred_mask_o;
end
always @(posedge clk)
if (rst)
	pred_no_i <= 5'h0;
else begin
	if (en)
		pred_no_i <= pred_no_o;
end
always @(posedge clk)
if (rst)
	fregs_i <= 15'h0;
else begin
	if (en)
		fregs_i <= fregs_o;
end

always @(posedge clk)
if (rst)
	vect_mask_i <= 8'h00;
else begin
	if (en)
		vect_mask_i <= vect_mask_o;
end
always @(posedge clk)
if (rst)
	Vm_i <= 9'h000;
else begin
	if (en)
		Vm_i <= Vm_o;
end

always @(posedge clk)
if (rst)
	pfx3_i <= 1'b0;
else begin
	if (en)
		pfx3_i <= pfx3_o;
end
always @(posedge clk)
if (rst)
	pfx3_cnt_i <= 3'h0;
else begin
	if (en)
		pfx3_cnt_i <= pfx3_cnt_o;
end
always @(posedge clk)
if (rst)
	pfx3_payload_i <= 9'h000;
else begin
	if (en)
		pfx3_payload_i <= pfx3_payload_o;
end

Qupls5_pkg::decode_bus_t [MWIDTH-1:0] dec;
Qupls5_pkg::pipeline_reg_t [MWIDTH-1:0] pr_dec;

always_ff @(posedge clk)
	if (en) pg_dec1 <= pg_mot;
always_ff @(posedge clk)
	if (en) pg_dec2 <= pg_dec1;

reg rd_ext;
reg [2:0] uop_mark1 [0:MAX_MICROOPS-1];
reg [2:0] uop_mark2 [0:MAX_MICROOPS-1];


generate begin : gDecoders
	for (g = 0; g < MWIDTH; g = g + 1)
Qupls5_decoder_qp5 udeci0
(
	.rst(rst),
	.clk(clk),
	.regFPCSR(regFPCSR),
	.en(en),
	.ip(pg_mot.pr[g].op.uop.ip),
	.om(cr0.om),
	.ipl(cr0.ipl),
	.instr(pg_mot.pr[g].op.uop),
	.dbo(dec[g])
);
end
endgenerate

reg [63:0] bsr0_tgt, bsr1_tgt, bsr2_tgt, bsr3_tgt;
reg [63:0] jsr0_tgt, jsr1_tgt, jsr2_tgt, jsr3_tgt;
reg [63:0] new_address;

reg predicted_correctly;


always_comb
if (rst) begin
	p_override = FALSE;
	new_address_o = Qupls5_pkg::RSTPC;
    hwi_ignore = FALSE;
	fregs_o = 15'd0;
	foreach (pr_dec[n9])
		pr_dec[n9] = fnPregNop();
	bsr0_tgt = Qupls5_pkg::RSTPC;
	bsr1_tgt = Qupls5_pkg::RSTPC;
	bsr2_tgt = Qupls5_pkg::RSTPC;
	bsr3_tgt = Qupls5_pkg::RSTPC;
	jsr0_tgt = Qupls5_pkg::RSTPC;
	jsr1_tgt = Qupls5_pkg::RSTPC;
	jsr2_tgt = Qupls5_pkg::RSTPC;
	jsr3_tgt = Qupls5_pkg::RSTPC;
end
else begin
	hwi_ignore = FALSE;
	fregs_o = 15'd0;
	
	pr_dec[0] = pg_mot.pr[0].op;
	pr_dec[1] = pg_mot.pr[1].op;
	pr_dec[2] = pg_mot.pr[2].op;
	pr_dec[3] = pg_mot.pr[3].op;
	
	if (stomp_dec) begin
		pr_dec[0].v = INV;
		pr_dec[1].v = INV;
		pr_dec[2].v = INV;
		pr_dec[3].v = INV;
	end

	pr_dec[0].decbus = dec[0];
	pr_dec[1].decbus = dec[1];
	pr_dec[2].decbus = dec[2];
	pr_dec[3].decbus = dec[3];

	// Apply interrupt masking.
	// Done by clearing the hardware interrupt flag.
	// Hardware interrupts are recognized only for a group since all instructions 
	// in the group are processed in the same clock cycle. An interrupt cannot
	// happen in the middle of a group. This means we only need check the masking
	// of the first instruction of the group. If the first instruction was not
	// masked, and a later one was, then the interrupt will still occur, but the
	// later instructions will not be executed.

	// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
	// ATOM modifier support
	// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
	if (SUPPORT_ATOM) begin
		pr_dec[0].atom_count = atom_count_i;
		hwi_ignore = FALSE;
		if ((|pr_dec[0].atom_count|fregs_i.v) && pr_dec[0].v) begin
			hwi_ignore = TRUE;
		end

		if (dec[0].atom && pr_dec[0].v)
			pr_dec[1].atom_count = pg_mot.pr[0].op.uop.imm[3:0];
		// Note to mask instructions not micro-ops, by detecting the lead micro-op
		// of the instruction.
		else if (!pr_dec[0].ssm && pr_dec[0].uop.lead && |pr_dec[0].atom_count)
			pr_dec[1].atom_count = pr_dec[0].atom_count - 4'd1;
		else
			pr_dec[1].atom_count = pr_dec[0].atom_count;
		if (pr_dec[0].hwi & ~hwi_ignore)
			pr_dec[1].v = INV;

		if (dec[1].atom && pr_dec[1].v)
			pr_dec[2].atom_count = pg_mot.pr[1].op.uop.imm[3:0];
		else if (!pr_dec[1].ssm && pr_dec[1].uop.lead && |pr_dec[1].atom_count)
			pr_dec[2].atom_count = pr_dec[1].atom_count - 4'd1;
		else
			pr_dec[2].atom_count = pr_dec[1].atom_count;
		if (pr_dec[0].hwi & ~hwi_ignore)
			pr_dec[2].v = INV;

		if (dec[2].atom && pr_dec[2].v)
			pr_dec[3].atom_count = pg_mot.pr[2].op.uop.imm[3:0];
		else if (!pr_dec[2].ssm && pr_dec[2].uop.lead && |pr_dec[2].atom_count)
			pr_dec[3].atom_count = pr_dec[2].atom_count - 4'd1;
		else
			pr_dec[3].atom_count = pr_dec[2].atom_count;
		if (pr_dec[0].hwi & ~hwi_ignore)
			pr_dec[3].v = INV;

		if (dec[3].atom && pr_dec[3].v)
			atom_count_o = pg_mot.pr[3].op.uop.imm[3:0];
		else if (!pr_dec[3].ssm && pr_dec[3].uop.lead && |pr_dec[3].atom_count)
			atom_count_o = pr_dec[3].atom_count - 4'd1;
		else
			atom_count_o = pr_dec[3].atom_count;
	end
	
	// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
	// PRED modifier support
	// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
	if (SUPPORT_PRED) begin
		pr_dec[0].decbus.pred_mask = pred_mask_i;
		pr_dec[0].decbus.pred_no = pred_no_i;
		if (dec[0].pred && pr_dec[0].v) begin
			pr_dec[0].decbus.pred_no = pr_dec[0].decbus.pred_no + 5'd1;
			pr_dec[1].decbus.pred_mask = pg_mot.pr[0].op.uop.imm[15:0];
			pr_dec[1].decbus.pred_no = pr_dec[0].decbus.pred_no;
		end
		else if (!pr_dec[0].ssm && pr_dec[0].uop.lead && |pr_dec[0].pred_mask) begin
			pr_dec[1].decbus.pred_mask = pr_dec[0].uop.imm[15:0] >> 2'd2;
			pr_dec[1].decbus.pred_no = pr_dec[0].decbus.pred_no;
		end
		else begin
			pr_dec[1].decbus.pred_mask = pr_dec[0].uop.imm[15:0];
			pr_dec[1].decbus.pred_no = pr_dec[0].decbus.pred_no;
		end

		if (dec[1].pred && pr_dec[1].v) begin
			pr_dec[1].decbus.pred_no = pr_dec[1].decbus.pred_no + 5'd1;
			pr_dec[2].decbus.pred_mask = pg_mot.pr[1].op.uop.imm[15:0];
			pr_dec[2].decbus.pred_no = pr_dec[1].decbus.pred_no;
		end
		else if (!pr_dec[1].ssm && pr_dec[1].uop.lead && |pr_dec[1].pred_mask) begin
			pr_dec[2].decbus.pred_mask = pr_dec[1].uop.imm[15:0] >> 2'd2;
			pr_dec[2].decbus.pred_no = pr_dec[1].decbus.pred_no;
		end
		else begin
			pr_dec[2].decbus.pred_mask = pr_dec[1].decbus.pred_mask;
			pr_dec[2].decbus.pred_no = pr_dec[1].decbus.pred_no;
		end

		if (dec[2].pred && pr_dec[2].v) begin
			pr_dec[2].decbus.pred_no = pr_dec[2].decbus.pred_no + 5'd1;
			pr_dec[3].decbus.pred_mask = pg_mot.pr[2].op.uop.imm[15:0];
			pr_dec[3].decbus.pred_no = pr_dec[2].decbus.pred_no;
		end
		else if (!pr_dec[2].ssm && pr_dec[2].uop.lead && |pr_dec[2].pred_mask) begin
			pr_dec[3].decbus.pred_mask = pr_dec[2].uop.imm[15:0] >> 2'd2;
			pr_dec[3].decbus.pred_no = pr_dec[2].decbus.pred_no;
		end
		else begin
			pr_dec[3].decbus.pred_mask = pr_dec[2].uop.imm[15:0];
			pr_dec[3].decbus.pred_no = pr_dec[2].decbus.pred_no;
		end

		if (dec[3].pred && pr_dec[3].v) begin
			pred_no_o = pr_dec[3].decbus.pred_no + 5'd1;
			pred_mask_o = pg_mot.pr[3].op.uop.imm[15:0];
		end
		else if (!pr_dec[3].ssm && pr_dec[3].uop.lead && |pr_dec[3].pred_mask) begin
			pred_mask_o = pr_dec[3].decbus.pred_mask >> 2'd2;
			pred_no_o = pr_dec[3].decbus.pred_no;
		end
		else begin
			pred_mask_o = pr_dec[3].decbus.pred_mask;
			pred_no_o = pr_dec[3].decbus.pred_no;
		end
	end


	// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
	// Apply carry mod to instructions in same group, and adjust
	// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
	if (SUPPORT_CARRY) begin
		pr_dec[0].carry_mod = carry_mod_i;
		if (dec[0].carry && pr_dec[0].v) begin
			pr_dec[1].carry_mod = pg_mot.pr[0].op.uop;
		end
		else begin
			pr_dec[1].carry_mod = pr_dec[0].carry_mod;
			if (!pr_dec[0].ssm) begin
				pr_dec[1].carry_mod[0] = pr_dec[0].carry_mod[10];
				pr_dec[1].carry_mod[23:9] = {2'd0,pr_dec[0].carry_mod[23:11]};
			end
		end
		if (dec[1].carry && pr_dec[1].v) begin
			pr_dec[2].carry_mod = pg_mot.pr[1].op.uop;
		end
		else begin
			pr_dec[2].carry_mod = pr_dec[1].carry_mod;
			if (!pr_dec[1].ssm) begin
				pr_dec[2].carry_mod[0] = pr_dec[1].carry_mod[10];
				pr_dec[2].carry_mod[23:9] = {2'd0,pr_dec[1].carry_mod[23:11]};
			end
		end
		if (dec[2].carry && pr_dec[2].v) begin
			pr_dec[3].carry_mod = pg_mot.pr[2].op.uop;
		end
		else begin
			pr_dec[3].carry_mod = pr_dec[2].carry_mod;
			if (!pr_dec[2].ssm) begin
				pr_dec[3].carry_mod[0] = pr_dec[2].carry_mod[10];
				pr_dec[3].carry_mod[23:9] = {2'd0,pr_dec[2].carry_mod[23:11]};
			end
		end
		if (pr_dec[3].v)
		if (dec[3].carry & pr_dec[3].v) begin
			carry_mod_o = pg_mot.pr[3].op.uop;
		end
		else begin
			carry_mod_o = pr_dec[3].carry_mod;
			if (!pr_dec[3].ssm) begin
				carry_mod_o[0] = pr_dec[3].carry_mod[10];
				carry_mod_o[23:9] = {2'd0,pr_dec[3].carry_mod[23:11]};
			end
		end
	end

	pr_dec[0].om = cr0.om;
	pr_dec[1].om = cr0.om;
	pr_dec[2].om = cr0.om;
	pr_dec[3].om = cr0.om;

	// Instructions following a BSR / JSR in the same pipeline group are never
	// executed, whether predicted correctly or not.
	// If correctly predicted, the incoming MUX stage will begin with the
	// correct address.
	if (!stomp_dec) begin
		if (pr_dec[0].decbus.bsr|pr_dec[0].decbus.jsr) begin
			pr_dec[1] = fnPregNop();
			pr_dec[2] = fnPregNop();
			pr_dec[3] = fnPregNop();
		end
		else if (pr_dec[1].decbus.bsr|pr_dec[1].decbus.jsr) begin
			pr_dec[2] = fnPregNop();
			pr_dec[3] = fnPregNop();
		end
		else if (pr_dec[2].decbus.bsr|pr_dec[2].decbus.jsr) begin
			pr_dec[3] = fnPregNop();
		end
	end

	// Note constant imm has already been shifted left once.
	bsr0_tgt = {pr_dec[0].decbus.imma} + pg_mot.pr[0].op.uop.ip;
	bsr1_tgt = {pr_dec[1].decbus.imma} + pg_mot.pr[1].op.uop.ip;
	bsr2_tgt = {pr_dec[2].decbus.imma} + pg_mot.pr[2].op.uop.ip;
	bsr3_tgt = {pr_dec[3].decbus.imma} + pg_mot.pr[3].op.uop.ip;
	jsr0_tgt = {pr_dec[0].decbus.imma};
	jsr1_tgt = {pr_dec[1].decbus.imma};
	jsr2_tgt = {pr_dec[2].decbus.imma};
	jsr3_tgt = {pr_dec[3].decbus.imma};

	// We want to match the new address against what the MOT stage address was in 
	// the previous cycle.
	new_address_o = Qupls5_pkg::RSTPC;
	p_override = FALSE;
	override_pos = 3'd7;
	if (!(seeking[pr_dec[0].uop.stream.thread] && pr_dec[n10].uop.stream==seek_address[pr_dec[0].uop.stream.thread].stream)) begin
		if (pg_mot.hdr.ip.stream == pg_dec.hdr.ip.stream) begin
			if (pr_dec[0].decbus.bsr|pr_dec[0].decbus.jsr) begin
				new_address_o = pr_dec[0].decbus.bsr ? bsr0_tgt : jsr0_tgt;
				if (new_address_o!=(pg_mot.pr[0].op.uop.ip)) begin
					p_override = TRUE;
					override_pos = 3'd0;
				end
			end
			else if (pr_dec[1].decbus.bsr|pr_dec[1].decbus.jsr) begin
				new_address_o = pr_dec[1].decbus.bsr ? bsr1_tgt : jsr1_tgt;
				if (new_address_o!=(pg_mot.pr[0].op.uop.ip)) begin
					p_override = TRUE;
					override_pos = 3'd1;
				end
			end
			else if (pr_dec[2].decbus.bsr|pr_dec[2].decbus.jsr) begin
				new_address_o = pg_dec.pr[2].op.decbus.bsr ? bsr2_tgt : jsr2_tgt;
				if (new_address_o!=(pg_dec.pr[0].op.uop.ip)) begin
					p_override = TRUE;
					override_pos = 3'd2;
				end
			end
			else if (pr_dec[3].decbus.bsr|pr_dec[3].decbus.jsr) begin
				new_address_o = pg_dec.pr[3].op.decbus.bsr ? bsr3_tgt : jsr3_tgt;
				if (new_address_o!=(pg_dec.pr[0].op.uop.ip)) begin
					p_override = TRUE;
					override_pos = 3'd3;
				end
			end
		end
	end
end

// We want the override to pulse.
// Locally generated.
always_ff @(posedge clk)
if (rst)
	p_overrided <= TRUE;
else begin
	if (en)
		p_overrided <= p_override;
end

always_comb
	predicted_correctly_o = !(en && p_override && !p_overrided);


// If a mis-prediction occurs the instructions in the pipeline following the
// miss need to be stomped on. This is tricky because we do not know how many
// micro-ops that might be due to micro-op expansion and FIFOing. So, we
// stomp on instructions until the desired address is reached.
// Note also that instructions in a different stream are not stomped on.
// Seeking is maintained on a pre thread basis.

always_ff @(posedge clk)
if (rst) begin
	for (n15 = 0; n15 < THREADS; n15 = n15 + 1) begin
		seek[n15] <= TRUE;
		seek_address[n15] <= fnRstIP();
	end
end
else begin
	if (p_override) begin
		seek[pr_dec[override_pos].uop.stream.thread] <= TRUE;
		seek_address[pr_dec[override_pos].uop.stream.thread].cap.address <= new_address_o;
		seek_address[pr_dec[override_pos].uop.stream.thread].stream <= pr_dec[override_pos].uop.stream;
	end
	if (pr_dec[0].uop.ip==seek_address[pr_dec[0].uop.stream.thread].cap.address &&
		pr_dec[0].uop.stream==seek_address[pr_dec[0].uop.stream.thread].stream) begin
		seek[pr_dec[0].uop.stream.thread] <= FALSE;
	end
end

always_comb
	seeking = seek && (pr_dec[0].uop.ip!=seek_address[pr_dec[0].uop.stream.thread].cap.address ||
	   pr_dec[0].uop.stream!=seek_address[pr_dec[0].uop.stream.thread].stream);

// Set the pipeline register.

always_ff @(posedge clk)
if (rst) begin
	pg_dec <= {$bits(Qupls5_pkg::pipeline_group_reg_t){1'b0}};
	foreach (pg_dec.pr[n10])
		pg_dec.pr[n10] <= fnROBNop();
end
else begin
	if (en) begin
		pg_dec <= pg_mot;
		pg_dec.pr[0].op.hwi_level <= pg_mot.hdr.irq.level;
		if (hwi_ignore) begin
			if (pg_mot.hdr.irq.level != 6'd63) begin
				pg_dec.hdr.hwi <= FALSE;
				pg_dec.pr[0].op.hwi <= FALSE;
			end
		end
		foreach (pg_dec.pr[n10]) begin
			// Let instructions for a different stream through.
			if (seeking[pr_dec[0].uop.stream.thread] && pr_dec[n10].uop.stream==seek_address[pr_dec[0].uop.stream.thread].stream)
				pg_dec.pr[n10] <= fnROBNop();
			else begin
				pg_dec.pr[n10].v <= VAL;
				pg_dec.pr[n10].op <= pr_dec[n10];
				if (pr_dec[n10].decbus.nop) begin
					pg_dec.pr[n10].stomped <= TRUE;
					pg_dec.pr[n10].done <= 2'b11;
				end
				/*
				if (pr_dec[n10].uop.opcode==Qupls5_pkg::fnNop() && !pr_dec[n10].decbus.nop) begin
					$display("Missed flagging NOP as NOP");
					$finish;
				end
				*/
			end
			if (branch_resolved) begin
				if (pg_mot.pr[n10].op.uop.stream.stream!=live_stream.stream && pg_mot.pr[n10].op.uop.stream.thread==live_stream.thread)
					pg_dec.pr[n10] <= fnROBNop();
			end
		end
	end
end

endmodule
