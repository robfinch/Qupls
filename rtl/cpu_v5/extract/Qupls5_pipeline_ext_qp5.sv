// ============================================================================
//        __
//   \\__/ o\    (C) 2023-2026  Robert Finch, Waterloo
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
// Multiplex a hardware interrupt into the instruction stream.
// Multiplex micro-code instructions into the instruction stream.
// Modify instructions for register bit lists.
// Handle an instruction prefix.
//
// 5000 LUTs / 3300 FFs / 260 MHz
// ============================================================================

import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_pipeline_ext_qp5(rst_i, clk_i, en_i,
	kept_stream, stomp_ext, nop_o, carry_mod_fet, ssm_flag, hwipc_fet,
	irq_fet, irq_in_fet, irq_sn_fet, ipl_fet, pt_fet, pt_dec, p_override, po_bno,
	branchmiss, misspc_fet, flush_fet, active_irq_vector, irq_i,
	micro_machine_active, cline_fet, cline_ext,
	reglist_active, grp_i, grp_o, btb_pc, exc_i, excv_i,
	takb_fet, vl, branch_resolved, live_stream,
	pc0_fet, uop_num_fet, uop_num_ext, ip_lo_i, ip_hi_i,
	ls_bmf_i, pack_regs_i, scale_regs_i, regcnt_i,
	pg_ext, new_stream, alloc_stream, do_stomp,
	new_address_o, do_ret, ret_pc, do_call, get,
	alloc_chkpt, cndx, restore, rst_cp);
parameter MWIDTH = Qupls5_pkg::MWIDTH;
parameter THREADS = Qupls5_pkg::THREADS;
parameter QP5 = Qupls5_pkg::QP5;
parameter POW = Qupls5_pkg::POW;
localparam STOMP_NDX = 3;
input rst_i;
input clk_i;
input irq_fet;
input Qupls5_pkg::irq_info_packet_t irq_in_fet;
input cpu_types_pkg::seqnum_t irq_sn_fet;
input [5:0] ipl_fet;
input cpu_types_pkg::pc_address_t active_irq_vector;
input [5:0] irq_i;
input en_i;
input branch_resolved;
input cpu_types_pkg::pc_stream_t live_stream;
input cpu_types_pkg::pc_stream_t kept_stream;
input stomp_ext;
output reg nop_o;
input [31:0] carry_mod_fet;
input ssm_flag;
input Qupls5_pkg::pc_address_ex_t hwipc_fet;
input micro_machine_active;
input reglist_active;
input branchmiss;
input Qupls5_pkg::pc_address_ex_t misspc_fet;
input flush_fet;
input [1023:0] cline_fet;
output reg [1023:0] cline_ext;
input [2:0] grp_i;
output reg [2:0] grp_o;
input Qupls5_pkg::pc_address_ex_t btb_pc;
input Qupls5_pkg::pc_address_ex_t pc0_fet;
input [2:0] uop_num_fet;
output reg [2:0] uop_num_ext;
input [3:0] takb_fet;
input [3:0] pt_fet;
output reg [3:0] pt_dec;
output reg p_override;
output reg [6:0] po_bno [0:3];
input [4:0] vl;
input ls_bmf_i;
input pack_regs_i;
input [2:0] scale_regs_i;
input cpu_types_pkg::aregno_t regcnt_i;
output Qupls5_pkg::pipeline_group_reg_t pg_ext;
/*
output cpu_types_pkg::mc_address_t mcip0_o;
output cpu_types_pkg::mc_address_t mcip1_o;
output cpu_types_pkg::mc_address_t mcip2_o;
output cpu_types_pkg::mc_address_t mcip3_o;
*/
output reg do_stomp;
output Qupls5_pkg::pc_address_ex_t new_address_o;
output reg do_ret;
output Qupls5_pkg::pc_address_ex_t ret_pc;
output reg do_call;
input get;
input cpu_types_pkg::pc_stream_t [THREADS-1:0] new_stream;
output reg alloc_stream;
input excv_i;
input Qupls5_pkg::cause_code_t exc_i;
// Checkpointing
output reg [MWIDTH-1:0] alloc_chkpt;
input checkpt_ndx_t [MWIDTH-1:0] cndx;
input restore;
input checkpt_ndx_t rst_cp;
input [63:0] ip_lo_i;
input [63:0] ip_hi_i;

genvar g;
integer unsigned nn,hh,n1,n2,n4,n5,n6,n7,n8;
integer n3;	// must be signed
reg [MWIDTH-1:0] next_alloc_chkpt;
Qupls5_pkg::pc_address_ex_t [MWIDTH:0] pc_fet;
Qupls5_pkg::pc_address_ex_t [MWIDTH-1:0] pc_ext;
reg [5:0] ipl_ext;
Qupls5_pkg::irq_info_packet_t irq_in_ext;
cpu_types_pkg::seqnum_t irq_sn_ext;
reg irq_ext;
wire [5:0] jj;
reg [5:0] kk;
wire ls_bmf = ls_bmf_i;
wire pack_regs = pack_regs_i;
cpu_types_pkg::aregno_t regcnt;
Qupls5_pkg::rob_entry_t [MWIDTH-1:0] ins_ext;
Qupls5_pkg::rob_entry_t [MWIDTH-1:0] ins_fet;
reg [191:0] ic_line_aligned;
reg [191:0] prev_ic_line_aligned;
reg ld;
reg [2:0] override_pos;
reg p_overrided;
reg [7:0] seqnum;
checkpt_ndx_t next_checkpoint;
checkpt_ndx_t rst_cp2;
Qupls5_pkg::micro_op_t [MWIDTH-1:0] uop;
reg prev_ssm_flag;
wire [5:0] nop2;
wire [1:0] prev_nop;
reg [3:0] branch_stomp;

wire [MWIDTH-1:0] bsr;
wire [MWIDTH-1:0] jsr;
wire [MWIDTH-1:0] bra;
wire [MWIDTH-1:0] jmp;
wire [MWIDTH-1:0] bcc;
wire [MWIDTH-1:0] bcc_reg;
wire [MWIDTH-1:0] rtd;
wire [MWIDTH-1:0] sys;
wire [MWIDTH-1:0] nop;
wire [MWIDTH-1:0] smij;
reg bcr;
reg [MWIDTH-1:0] nop_lead;	// NOP out leading instructions
reg chgflow,chgflow0,chgflow1,chgflow2,chgflow3,chgflowi;
reg p_override0123,p_override123,p_override23,p_override3;
Qupls5_pkg::micro_op_t prev_xop;
Qupls5_pkg::pc_address_ex_t prev_xop_addr;
reg xop_v;
reg p_override_dummy;
reg [6:0] po_bno_dummy;
cpu_types_pkg::pc_stream_t [3:0] branch_stream;
reg [63:0] overhang [0:MWIDTH-1];
reg [63:0] adr;

delay2 #(.WID($bits(checkpt_ndx_t))) udly1 (.clk(clk_i), .ce(en_i), .i(rst_cp), .o(rst_cp2));

always_ff @(posedge clk_i)
if (rst_i)
	seqnum <= 8'd0;
else begin
	if (en_i)
		seqnum <= seqnum + MWIDTH;
end

always_ff @(posedge clk_i)
if (rst_i)
	prev_ssm_flag <= 1'b0;
else begin
	if (en_i)
		prev_ssm_flag <= ssm_flag;
end

always_comb
begin
	foreach (pc_fet[n5]) begin
		pc_fet[n5] = pc0_fet;
		pc_fet[n5].cap.address = pc0_fet.cap.address + n5*4;
	end
end

always_ff @(posedge clk_i)
if (rst_i) begin
	foreach(pc_ext[n6])
		pc_ext[n6] <= fnRstIP();
end
else begin
	foreach(pc_ext[n6])
		if (en_i)
			pc_ext[n6] <= pc_fet[n6];
end

always_comb regcnt = regcnt_i;

always_comb
begin
  adr = pc0_fet.cap.address;
  // Right align instructions for extract.
  ic_line_aligned = {{32{fnNopInsn()}},cline_fet} >> {adr[5:1],4'd0};
end
		
generate begin : gUop
	for (g = 0; g < MWIDTH; g = g + 1)
		always_ff @(posedge clk_i)
		begin
			if (en_i) begin
				// Convert raw to micro-ops.
				uop[g] <= Qupls5_pkg::fnMapRawToUop(ic_line_aligned[g*32+31:g*32]);
				uop[g].ip <= pc_fet[g].cap.address;
				uop[g].stream <= pc_fet[g].stream;
				overhang[g] <= ic_line_aligned[(g+2)*32+31:(g+1)*32];
			end
		end
end
endgenerate


Qupls5_pkg::pc_address_ex_t prev_pc0_fet;
always_ff @(posedge clk_i)
if (rst_i) begin
	prev_ic_line_aligned <= 192'd0;
	prev_pc0_fet <= {$bits(Qupls5_pkg::pc_address_ex_t){1'b0}};
end
else begin
	if (en_i) begin
		prev_ic_line_aligned <= ic_line_aligned;
		prev_pc0_fet <= pc0_fet;
	end
end

always_ff @(posedge clk_i)
if (rst_i)
	cline_ext <= 1024'd0;
else begin
	if (en_i)
		cline_ext <= cline_fet;
end


/* Under construction
reg [3:0] p_override1, p_override2;
reg [4:0] po_bno1 [0:3];
reg [4:0] po_bno2 [0:3];
*/

/* under construction
always_ff @(posedge clk_i)
if (rst_i)
else begin
	if (en_i) begin
		p_override1 <= p_override && ;
		p_override2 <= p_override1;
		po_bno1 <= po_bno;
		po_bno2 <= po_bno1;
	end
end
*/

// If there was a branch miss, instructions before the miss PC should not be
// executed.
/*
always_comb nop0 = (stomp_fet && pc0_fet.bno_t!=stomp_bno) || (branchmiss && misspc_fet.pc > pc0_fet.pc);
always_comb nop1 = (stomp_fet && pc1_fet.bno_t!=stomp_bno) || (branchmiss && misspc_fet.pc > pc1_fet.pc);
always_comb nop2 = (stomp_fet && pc2_fet.bno_t!=stomp_bno) || (branchmiss && misspc_fet.pc > pc2_fet.pc);
always_comb nop3 = (stomp_fet && pc3_fet.bno_t!=stomp_bno) || (branchmiss && misspc_fet.pc > pc3_fet.pc);
*/
// Stomp on instructions in the same instruction group following the overrride location.
generate begin : gNop
	for (g = 0; g < MWIDTH; g = g + 1)
		always_comb nop_lead[g] = (branchmiss && misspc_fet.cap.address > pc_fet[g].cap.address);
end
endgenerate
/*
always_comb nop0 = FALSE;
always_comb nop1 = FALSE;
always_comb nop2 = FALSE;
always_comb nop3 = FALSE;
*/
Qupls5_pkg::pc_address_ex_t [MWIDTH-1:0] bsr_tgts,jsr_tgts,bcc_tgts,btgts,sys_tgts,smij_tgts;

generate begin : gExtDecode
	for (g = 0; g < MWIDTH; g = g + 1) begin
		Qupls5_ext_decode_qp5 usd1
			(
				.ip(pc_fet[g]),
				.instr(uop[g]),//ic_line_aligned[g*32+31:g*32]),
				.overhang(overhang[g]),
				.bsr(bsr[g]),
				.jsr(jsr[g]),
				.bra(bra[g]),
				.jmp(jmp[g]),
				.bcc(bcc[g]),
				.bcc_reg(bcc_reg[g]),
				.rtd(rtd[g]),
				.sys(sys[g]),
				.nop(nop[g]),
				.smij(smij[g]),
				.bsr_tgt(bsr_tgts[g]),
				.jsr_tgt(jsr_tgts[g]),
				.bcc_tgt(bcc_tgts[g]),
				.sys_tgt(sys_tgts[g]),
				.smij_tgt(smij_tgts[g])
			);
			
		always_comb
			case(1'b1)
			bsr[g]:	btgts[g] = bsr_tgts[g];
			bra[g]: btgts[g] = bsr_tgts[g];
			jsr[g]: btgts[g] = jsr_tgts[g];
			jmp[g]: btgts[g] = jsr_tgts[g];
			bcc[g]: btgts[g] = bcc_tgts[g];
			bcc_reg[g]: btgts[g] = pc_fet[g+1];
			sys[g]:	btgts[g] = sys_tgts[g];
			smij[g]: btgts[g] = smij_tgts[g];
			default:	btgts[g] = Qupls5_pkg::RSTPC;
			endcase
	end
end
endgenerate


assign chgflow0 = (bsr[0] | jsr[0] | bcc[0] | bra[0] | jmp[0] | bcc_reg[0] | sys[0] | smij[0]) & ~nop2[0] & ~branch_stomp[STOMP_NDX];
assign chgflow1 = (bsr[1] | jsr[1] | bcc[1] | bra[1] | jmp[1] | bcc_reg[1] | sys[1] | smij[1]) & ~nop2[1] & ~branch_stomp[STOMP_NDX];
assign chgflow2 = (bsr[2] | jsr[2] | bcc[2] | bra[2] | jmp[2] | bcc_reg[2] | sys[2] | smij[2]) & ~nop2[2] & ~branch_stomp[STOMP_NDX];
assign chgflow3 = (bsr[3] | jsr[3] | bcc[3] | bra[3] | jmp[3] | bcc_reg[3] | sys[3] | smij[3]) & ~nop2[3] & ~branch_stomp[STOMP_NDX];
assign chgflowi = irq_i > ipl_fet || irq_i==6'd63;
assign chgflow = chgflow0|chgflow1|chgflow2|chgflow3 | chgflowi;

/*
always_comb jmpi0 = ins_ext[0].ins.opcode==OP_JSRI && ins_ext[0].ins.Rt==3'd0;
always_comb jmpi1 = ins_ext[1].ins.opcode==OP_JSRI && ins_ext[1].ins.Rt==3'd0;
always_comb jmpi2 = ins_ext[2].ins.opcode==OP_JSRI && ins_ext[2].ins.Rt==3'd0;
always_comb jmpi3 = ins_ext[3].ins.opcode==OP_JSRI && ins_ext[3].ins.Rt==3'd0;
always_comb jsri0 = ins_ext[0].ins.opcode==OP_JSRI && ins_ext[0].ins.Rt!=3'd0;
always_comb jsri1 = ins_ext[1].ins.opcode==OP_JSRI && ins_ext[1].ins.Rt!=3'd0;
always_comb jsri2 = ins_ext[2].ins.opcode==OP_JSRI && ins_ext[2].ins.Rt!=3'd0;
always_comb jsri3 = ins_ext[3].ins.opcode==OP_JSRI && ins_ext[3].ins.Rt!=3'd0;
*/

// Figure whether a subroutine call, or return is being performed. Note
// precedence. Only the first one to be performed is detected.

// Determine the point at which subsequent instructions are invalidated.
// Interrupts are treated as if they occurred in the first slot of the
// group.
always_comb
begin
	// Default beyond the number of instructions in a group.
	override_pos = 3'd7;
	if (chgflow0|chgflowi)
		override_pos = 3'd0;
	else if (chgflow1)
		override_pos = 3'd1;
	else if (chgflow2)
		override_pos = 3'd2;
	else if (chgflow3)
		override_pos = 3'd3;
end

// If it is a conditional branch or return the destination address is not
// immediately known. For a conditional branch, there are two paths that
// might be taken. Allocate another stream.

task tAllocStream;
input n;
begin
	if (bcc[n] || bcc_reg[n] || rtd[n]) begin
		alloc_stream = 1'b1;
		if (bcc_reg[n])
			bcr = 1'b1;
	end
end
endtask

// Detect when a new stream of instruction execution is needed. A new stream is
// needed only for conditional branches where it is unknown which stream is
// valid until the branch resolves. Unconditional transfers maintain the same
// stream.
// For a branch to register, a stream is always allocated.
always_comb
begin
	alloc_stream = 1'b0;
	bcr = 1'b0;
	casez({chgflowi,chgflow0,chgflow1,chgflow2,chgflow3})
	5'b1????:	alloc_stream = TRUE;
	5'b01???: tAllocStream(0);
	5'b001??: tAllocStream(1);
	5'b0001?: tAllocStream(2);
	5'b00001: tAllocStream(3);
	default:	;
	endcase
end

// New checkpoints are needed only for conditional branches.
always_comb
begin
	next_alloc_chkpt = 4'b0;
	if ((chgflow0|chgflowi) && (bcc[0]||bcc_reg[0]) && !nop2[0])
		next_alloc_chkpt[0] = TRUE;
	if ((chgflow1) && (bcc[1]||bcc_reg[1]))
		next_alloc_chkpt[1] = TRUE;
	if ((chgflow2) && (bcc[2]||bcc_reg[2]))
		next_alloc_chkpt[2] = TRUE;
	if ((chgflow3) && (bcc[3]||bcc_reg[3]))
		next_alloc_chkpt[3] = TRUE;
end

task tSetNewAddress;
input n;
begin
	new_address_o.cap.address = btgts[n].cap.address;
	new_address_o.stream = pc_fet[n].stream;
	if (bcc[n] || bcc_reg[n]) begin
		if (pt_fet[n]) begin
			new_address_o.cap.address = btgts[n].cap.address;
			new_address_o.stream = pc_fet[n].stream;
//			new_address_o.stream = new_stream[new_address_o.stream.thread].stream;
		end
		else begin
			new_address_o.cap.address = pc_fet[n] + 4'd4;
			new_address_o.stream = pc_fet[n].stream;
		end
	end
end
endtask

// Set destination PC for subroutine call or jump.
always_comb
begin
	new_address_o = pc_fet[0];
	casez({chgflowi,chgflow0,chgflow1,chgflow2,chgflow3})
	5'b1????:
		begin
			new_address_o.cap.address = active_irq_vector;
			new_address_o.stream = new_stream[new_address_o.stream.thread].stream;
		end
	5'b01???:	tSetNewAddress(0);
	5'b001??:	tSetNewAddress(1);
	5'b0001?:	tSetNewAddress(2);
	5'b00001:	tSetNewAddress(3);
	default:	;
	endcase
end

// Compute return PC for subroutine call.
always_comb
begin
	ret_pc = pc_fet[0];
	ret_pc.stream = pc_fet[0].stream;
	ret_pc.cap.address = Qupls5_pkg::RSTPC - pc0_fet.cap.base;
	ret_pc.stream = 5'd1;
	for (n3 = MWIDTH; n3 >= 0; n3 = n3 - 1)
		if (bsr[n3]|jsr[n3])
			ret_pc.cap.address = pc_ext[n3].cap.address + 4'd4;
		else if (smij)
			ret_pc.cap.address = smij_tgts[n3];
end

always_comb
if (rst_i) begin
	foreach(po_bno[n7])
		po_bno[n7] = 7'd0;
end
else begin
	foreach(po_bno[n7])
		po_bno[n7] = pc0_fet.stream.stream;
end

always_ff @(posedge clk_i)
if (rst_i) begin
	prev_xop <= {$bits(Qupls5_pkg::micro_op_t){1'b0}};
	prev_xop_addr <= {$bits(Qupls5_pkg::pc_address_ex_t){1'b0}};
end
else begin
	if (en_i) begin
		// If there was a XOP at the end of the previous bundle record for future
		// use. Otherwise clear the XOP.
		if (uop[MWIDTH-1].prefix && !chgflow) begin
			prev_xop <= uop[MWIDTH-1];
			prev_xop_addr <= pc_fet[MWIDTH-1];
		end
		else begin
			prev_xop <= {$bits(Qupls5_pkg::micro_op_t){1'b0}};
		end
	end
end

// To be valid the XOP must be just before the first instruction of the next
// sequential bundle.
always_comb
	xop_v = prev_xop_addr==pc_fet[0].cap.address-4'd4 && prev_xop.prefix;

reg [5:0] rstreg,resetreg;

// Set flag to stomp on instructions coming in after a branch until the 
// branch destination is reached.
always_ff @(posedge clk_i)
if (rst_i)
	branch_stomp <= 4'b00;
else begin
	if (en_i) begin
		branch_stomp <= {branch_stomp,1'b0};
		if (override_pos != 3'd7 && p_override && (bra[override_pos] || jmp[override_pos]
			|| bsr[override_pos] || jsr[override_pos]))
			branch_stomp <= 4'b1111;
		if (override_pos != 3'd7 && p_override && bcc[override_pos])// && takb_fet[override_pos])
			branch_stomp <= 4'b1111;
	end
end

always_ff @(posedge clk_i)
if (rst_i) begin
	branch_stream[0] <= 7'd1;
	branch_stream[1] <= 7'd1;
	branch_stream[2] <= 7'd1; 
	branch_stream[3] <= 7'd1; 
end
else begin
	if (en_i) begin
		if (override_pos != 3'd7 && p_override && bcc[override_pos])// && takb_fet[override_pos])
			branch_stream[0] <= uop[override_pos].stream;
		branch_stream[1] <= branch_stream[0];
		branch_stream[2] <= branch_stream[1];
		branch_stream[3] <= branch_stream[2];
	end
end

always_ff @(posedge clk_i)
if (rst_i)
	rstreg <= 6'd00;
else begin
	if (restore)
		rstreg <= 6'd1;
	else if (en_i)
		rstreg <= {rstreg,1'b0};
end
always_ff @(posedge clk_i)
if (rst_i)
	resetreg <= 6'h3f;
else begin
	if (en_i)
		resetreg <= {resetreg,1'b0};
end

Qupls5_ext_force_nop ufn1
(
	.rst(rst_i),
	.clk(clk_i),
	.en(en_i),
	.chgflow(chgflow),
	.uop(uop),
	.nop(nop2),
	.prev_nop(prev_nop)
);

// Set the pipeline register.
// On reset the pipeline is loaded with NOPs. Otherwise it is advanced based on
// inputs from the previous stage. Hold onto the value if the pipeline is not
// advanced.
// Invalidating the pipeline here is simple because there have been no renamed
// registers assigned. Therefore, we can just mark invalidated by setting the
// done and stomp status.
always_ff @(posedge clk_i)
if (rst_i) begin
	pg_ext <= {$bits(Qupls5_pkg::pipeline_group_reg_t){1'b0}};
	foreach (pg_ext.pr[n2])
		pg_ext.pr[n2] <= fnROBNop();
	next_checkpoint <= 5'd0;
end
else begin
	if (en_i) begin
		pg_ext <= {$bits(Qupls5_pkg::pipeline_group_reg_t){1'b0}};
		// Fill in the header.
		pg_ext.hdr.v <= !stomp_ext;
		pg_ext.hdr.irq_sn <= irq_sn_ext;
		pg_ext.hdr.irq <= irq_in_ext;
		pg_ext.hdr.old_ipl <= ipl_ext;
		pg_ext.hdr.hwi <= irq_ext;
		pg_ext.hdr.sn <= seqnum;
		pg_ext.hdr.bt <= FALSE;
		// Allow only one instruction through when single stepping.
		// ToDo: fix single stepping to allow prefixes.
		if (ssm_flag & ~prev_ssm_flag) begin
			pg_ext.pr[0].v <= VAL;
			pg_ext.pr[0].op.uop.seqnum <= seqnum;
			pg_ext.pr[0].op.cli <= pc_fet[0].cap.address[6:0];
			pg_ext.pr[0].op.uop <= uop[0];
//			pg_ext.pr[0].op.uop.ip <= pc_fet[0].cap.address;
			for (n1 = 1; n1 < MWIDTH; n1 = n1 + 1) begin
				pg_ext.pr[n1] <= fnROBNop();
				pg_ext.pr[n1].op.uop.seqnum <= seqnum + n1;
				pg_ext.pr[n1].op.ssm <= TRUE;
			end
		end
		else if (ssm_flag) begin
			for (n1 = 0; n1 < MWIDTH; n1 = n1 + 1) begin
				pg_ext.pr[n1] <= fnROBNop();
				pg_ext.pr[n1].op.uop.seqnum <= seqnum + n1;
				pg_ext.pr[n1].op.ssm <= TRUE;
			end
		end
		else begin
			pg_ext.flush <= flush_fet;
			// Fill in the pipeline slots.
			for (n2 = 0; n2 < MWIDTH; n2 = n2 + 1) begin
				if (resetreg[2])
					pg_ext.pr[n2] <= fnROBNop();
				// NOP out anything that comes in after a branch until the destination
				// address is reached. But only on the stream of the branch.
				// The stream of the following instructions may not be the same as 
				// that of the branch. In that case we do not want to stomp on the
				// instruction.
				else if (branch_stomp[STOMP_NDX])// && uop[n2].stream==branch_stream[0])
					pg_ext.pr[n2] <= fnROBNop();
				else begin
					pg_ext.pr[n2] <= {$bits(Qupls5_pkg::rob_entry_t){1'b0}};
					pg_ext.pr[n2].v <= VAL;
					pg_ext.pr[n2].wh <= n2;
					pg_ext.pr[n2].this_ndx <= 6'd0;
					pg_ext.pr[n2].pghn <= 5'd0;
					pg_ext.pr[n2].pghn_irq <= 5'd0;
					pg_ext.pr[n2].eip_offs <= n2*4;
					pg_ext.pr[n2].predrndx <= 6'd63;
					pg_ext.pr[n2].lsqndx <= 6'd63;
					pg_ext.pr[n2].brtgt <= Qupls5_pkg::RSTPC;
					pg_ext.pr[n2].exc <= Qupls5_pkg::FLT_NONE;
					pg_ext.pr[n2].om <= Qupls5_pkg::OM_SECURE;
					pg_ext.pr[n2].op.cli <= pc_ext[0].cap.address + (n2 * 4); 
					tCopyUop(n2,uop[n2],nop2[n2],overhang[n2]);
					pg_ext.pr[n2].done <= 2'b00;
					pg_ext.pr[n2].op.uop.v <= VAL;
					pg_ext.pr[n2].op.uop.seqnum <= seqnum + n2;
//					pg_ext.pr[n2].op.uop.ip <= pc_fet[0].cap.address + (n2 * 4);
//					pg_ext.pr[n2].op.uop.stream <= pc_fet[n2].stream;
					pg_ext.pr[n2].stomped <= FALSE;
					pg_ext.pr[n2].op.decbus.cause <= Qupls5_pkg::FLT_NONE;
					pg_ext.pr[n2].op.v <= VAL;
					if (takb_fet[n2])
						pg_ext.hdr.bt <= TRUE;
					pg_ext.pr[n2].op.bt <= takb_fet[n2];
					pg_ext.pr[n2].op.decbus.cause <= Qupls5_pkg::FLT_NONE;
					pg_ext.pr[n2].wh <= n2;
//					pg_ext.pr[n2].op.uop.stream <= pc_fet[n2].stream;
					if (nop_lead[n2]|nop[n2])
						tNopStomp(n2,pg_ext,pg_ext);
					// Exception earlier in the pipeline? (Bad IP detected in BTB)
					// Consume the exception.
					// We want this first as if the instruction stream got invalidated
					// (stomp or branch) then we do not care about this exception.
					if (excv_i) begin
						pg_ext.pr[n2].excv <= VAL;
						pg_ext.pr[n2].exc <= exc_i;
						pg_ext.pr[n2].done <= 2'b11;
					end
				end	// reset invalidation
			end
			// Note loop is needed at the outside, otherwise the stomp would be
			// reset by the next loop iteration.
			for (n2 = 0; n2 < MWIDTH; n2 = n2 + 1) begin
				// Branches need to set the pipeline invalid if the instruction stream
				// does not match the one resolved to be active. Note the thread must
				// also match. If the stream is for a different thread we do not want to
				// invalidate.
				if (branch_resolved) begin
					tBranchStomp(n2,1);
					break;
				end
			end
			// Stomp on instructions in the same bundle, following the one causing
			// a change of flow. If it is an unconditional branch we will always
			// stomp on following instructions. If it is a conditional branch
			// instructions will be stomped on only if the branch is predicted
			// taken.
			if (override_pos != 3'd7 && p_override &&
				(bra[override_pos] || jmp[override_pos])) begin
				tBranchStomp(override_pos,0);
			end
			if (override_pos != 3'd7 && p_override &&
				(bsr[override_pos] || jsr[override_pos])) begin
				tBranchStomp(override_pos,2);
			end
			// Here, the branch is not resolved yet, so it is not done and should
			// not be stomped on (opt 2).
			if (override_pos != 3'd7 && p_override && bcc[override_pos] && takb_fet[override_pos]) begin
				tBranchStomp(override_pos,2);
			end
		end
		if (prev_xop.prefix && xop_v)
			tPrefix(prev_xop,0);
		// Fuse a prefix into the next instruction.
		for (n1 = 0; n1 < MWIDTH; n1 = n1 + 1) begin
			if (n1 < MWIDTH-1 && uop[n1].prefix) begin
				tPrefix(uop[n1],n1+1);
				pg_ext.pr[n1].done <= 2'b11;
			end
			// Prefix was last in bundle. Cannot fuse into next, but it will be
			// fetched for the next bundle. So, just mark done in this bundle.
			else if (uop[n1].prefix)
				pg_ext.pr[n1].done <= 2'b11;
		end
		// Currently only one checkpoint is supported for an instruction group.
		begin
			if (rstreg[2])
				next_checkpoint <= rst_cp2;
			pg_ext.pr[0].op.uop.checkpoint <= next_checkpoint;
			pg_ext.pr[1].op.uop.checkpoint <= next_checkpoint;
			pg_ext.pr[2].op.uop.checkpoint <= next_checkpoint;
			pg_ext.pr[3].op.uop.checkpoint <= next_checkpoint;
			if (next_alloc_chkpt[0]) begin
//				pg_ext.pr[0].op.uop.checkpoint <= cndx[0];
				pg_ext.pr[1].op.uop.checkpoint <= cndx[0];
				pg_ext.pr[2].op.uop.checkpoint <= cndx[0];
				pg_ext.pr[3].op.uop.checkpoint <= cndx[0];
				next_checkpoint <= cndx[0];
			end
			if (next_alloc_chkpt[1]) begin
//				pg_ext.pr[1].op.uop.checkpoint <= cndx[1];
				pg_ext.pr[2].op.uop.checkpoint <= cndx[1];
				pg_ext.pr[3].op.uop.checkpoint <= cndx[1];
				next_checkpoint <= cndx[1];
			end
			if (next_alloc_chkpt[2]) begin
//				pg_ext.pr[2].op.uop.checkpoint <= cndx[2];
				pg_ext.pr[3].op.uop.checkpoint <= cndx[2];
				next_checkpoint <= cndx[2];
			end
			if (next_alloc_chkpt[3]) begin
//				pg_ext.pr[3].op.uop.checkpoint <= cndx[3];
				next_checkpoint <= cndx[3];
			end
		end
		// If an NMI or IRQ is happening, invalidate instruction and mark as
		// interrupted by external hardware.
		if (!(!(irq_fet) && !stomp_ext && !(ssm_flag && !(ssm_flag && !prev_ssm_flag)))) begin
			pg_ext.pr[0].v <= INV;
			pg_ext.pr[0].done <= 2'b11;
		end
		for (n4 = 1; n4 < MWIDTH; n4 = n4 + 1)
			if (!(!irq_fet && !stomp_ext && !ssm_flag)) begin
				pg_ext.pr[n4].v <= INV;
				pg_ext.pr[n4].done <= 2'b11;
				pg_ext.pr[n4].stomped <= TRUE;
				pg_ext.pr[n4].op.uop.dst <= FALSE;
			end
		pg_ext.pr[0].op.carry_mod <= carry_mod_fet;
	end
end

always_comb
	alloc_chkpt = next_alloc_chkpt;

// Advance the IRQ signals in the pipeline.
// These could maybe be moved into the pipeline group register.
always_ff @(posedge clk_i) if (rst_i) irq_sn_ext <= {$bits(cpu_types_pkg::seqnum_t){1'b0}}; else if (en_i) irq_sn_ext <= irq_sn_fet;
always_ff @(posedge clk_i) if (rst_i) irq_in_ext <= {$bits(Qupls5_pkg::irq_info_packet_t){1'b0}}; else if (en_i) irq_in_ext <= irq_in_fet;
always_ff @(posedge clk_i) if (rst_i) irq_ext <= 1'b0; else if (en_i) irq_ext <= irq_fet;
always_ff @(posedge clk_i) if (rst_i) ipl_ext <= 6'd0; else if (en_i) ipl_ext <= ipl_fet;
always_ff @(posedge clk_i) if (rst_i) nop_o <= TRUE; else if (en_i) nop_o <= stomp_ext;

always_ff @(posedge clk_i)
if (rst_i)
	uop_num_ext <= 3'b0;
else begin
	if (en_i)
		uop_num_ext <= uop_num_fet;
end

always_ff @(posedge clk_i)
if (rst_i)
	pt_dec <= 4'h0;
else begin
	if (en_i)
		pt_dec <= pt_fet;
end

// We just want p_override to pulse for long enough that the new address is set
// in the BTB. This is the next pipeline advance.
// Produce this signal locally.
always_ff @(posedge clk_i)
if (rst_i)
	p_overrided <= TRUE;
else begin
	if (en_i)
		p_overrided <= p_override;
end

// We could test the following but it is more hardware for little benefit.
// Note if the new address turned out to be the one predicted by the BTB
// then there is no need to override. The address predicted by the BTB
// will be the one in the fetch stage used to load extract!
// p_override signal may also be called !predicted_match_ext.
always_comb
	p_override = (en_i && chgflow /* && (override_pos == 3'd3 || new_address_o.cap.address != uop[(override_pos+2'd1)%MWIDTH].ip) &&*/
		// We must be staying in the same stream too.
		/*uop[override_pos].stream==pg_ext.pr[3].op.uop.stream*/);// && !p_overrided;	// What to match the stream against?
// Dead code
always_comb
	do_stomp = p_override & ~bcr;

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// Helper tasks
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

task tPrefix;
input Qupls5_pkg::micro_op_t prefix;
input integer ndx;
begin
	case(prefix.opcode)
	Qupls5_pkg::OP_EXTOP:
	begin
		pg_ext.pr[ndx].op.uop.Rs3 <= prefix.Rs3;
		pg_ext.pr[ndx].op.uop.Rs4 <= prefix.Rs4;
		pg_ext.pr[ndx].op.uop.vlen <= prefix.vlen;
		pg_ext.pr[ndx].op.uop.vn[3:2] <= prefix.vn[3:2];
		pg_ext.pr[ndx].op.uop.sc <= prefix.sc;
		pg_ext.pr[ndx].op.uop.op3 <= prefix.op3;
		pg_ext.pr[ndx].op.uop.ms[3:2] <= prefix.ms[3:2];
		pg_ext.pr[ndx].op.uop.src[2] <= prefix.src[2];
		pg_ext.pr[ndx].op.uop.src[4] <= prefix.src[4];
		pg_ext.pr[ndx].op.uop.has_prefix <= 1'b1;
	end
	Qupls5_pkg::OP_NDX:
	begin
		pg_ext.pr[ndx].op.uop.Rs2 <= prefix.Rs2;
		pg_ext.pr[ndx].op.uop.Rs3 <= prefix.Rs3;
		pg_ext.pr[ndx].op.uop.vlen <= prefix.vlen;
		pg_ext.pr[ndx].op.uop.vn[2:1] <= prefix.vn[2:1];
		pg_ext.pr[ndx].op.uop.sc <= prefix.sc;
		pg_ext.pr[ndx].op.uop.op3 <= prefix.op3;
		pg_ext.pr[ndx].op.uop.ms[2:1] <= prefix.ms[2:1];
		pg_ext.pr[ndx].op.uop.src[1] <= prefix.src[1];
		pg_ext.pr[ndx].op.uop.src[2] <= prefix.src[2];
		pg_ext.pr[ndx].op.uop.has_prefix <= 1'b1;
	end
	default:	;
	endcase
end
endtask

task tBranchStomp;
input integer n2;
input integer opt;
integer n;
begin
	foreach(pg_ext.pr[n]) begin
		// For a jmp/bra the stream must match to be stomped on.
		// For a branch resolution the stream must not match, but only on the same
		// thread.
		case(opt)
		0:
			if (n >= n2 && (uop[n].stream==live_stream || n==n2)) begin
				pg_ext.pr[n].excv <= INV;
				pg_ext.pr[n].op.excv <= INV;
				pg_ext.pr[n].done <= 2'b11;
				pg_ext.pr[n].op.v <= INV;
				pg_ext.pr[n].stomped <= TRUE;
				pg_ext.pr[n].op.uop.dst <= FALSE;
				pg_ext.pr[n].op.uop.opcode <= fnNop();
			end
		1:
			if (n >= n2 && (uop[n].stream.thread==live_stream.thread &&
				uop[n].stream.stream != live_stream.stream)) begin
				pg_ext.pr[n].excv <= INV;
				pg_ext.pr[n].op.excv <= INV;
				pg_ext.pr[n].done <= 2'b11;
				pg_ext.pr[n].op.v <= INV;
				pg_ext.pr[n].stomped <= TRUE;
				pg_ext.pr[n].op.uop.dst <= FALSE;
				pg_ext.pr[n].op.uop.opcode <= fnNop();
			end
		2:
			if (n > n2 && (uop[n].stream==live_stream)) begin
				pg_ext.pr[n].excv <= INV;
				pg_ext.pr[n].op.excv <= INV;
				pg_ext.pr[n].done <= 2'b11;
				pg_ext.pr[n].op.v <= INV;
				pg_ext.pr[n].stomped <= TRUE;
				pg_ext.pr[n].op.uop.dst <= FALSE;
				pg_ext.pr[n].op.uop.opcode <= fnNop();
			end
		default:	;
		endcase
	end
end
endtask

task tNopStomp;
input integer n2;
input Qupls5_pkg::pipeline_group_reg_t pg_ext_i;
output Qupls5_pkg::pipeline_group_reg_t pg_ext_o;
begin
	pg_ext_o <= pg_ext_i;
	pg_ext_o.pr[n2].excv <= INV;
	pg_ext_o.pr[n2].op.excv <= INV;
	pg_ext_o.pr[n2].done <= 2'b11;
	pg_ext_o.pr[n2].op.v <= INV;
	pg_ext_o.pr[n2].stomped <= TRUE;
	pg_ext_o.pr[n2].op.uop.dst <= FALSE;
	pg_ext_o.pr[n2].op.uop.opcode <= fnNop();
end
endtask

task tCopyUop;
input integer nn;
input Qupls5_pkg::micro_op_t uop;
input nop;
input [63:0] cnst;
begin
	pg_ext.pr[nn].op.uop.ip <= uop.ip;
	pg_ext.pr[nn].op.uop.stream <= uop.stream;
	pg_ext.pr[nn].op.uop.exc <= Qupls5_pkg::FLT_NONE;
	pg_ext.pr[nn].op.uop.lead <= uop.lead;
	pg_ext.pr[nn].op.uop.last <= uop.last;
	pg_ext.pr[nn].op.uop.num <= uop.num;
	pg_ext.pr[nn].op.uop.vlen <= uop.vlen;
	pg_ext.pr[nn].op.uop.ble <= uop.ble;
	pg_ext.pr[nn].op.uop.byteno <= uop.byteno;
	pg_ext.pr[nn].op.uop.imm <= uop.imm;
	pg_ext.pr[nn].op.uop.prefix <= uop.prefix;
	pg_ext.pr[nn].op.uop.has_prefix <= uop.has_prefix;
	pg_ext.pr[nn].op.uop.inc <= uop.inc;
	pg_ext.pr[nn].op.uop.iprel <= uop.iprel;
	pg_ext.pr[nn].op.uop.sc <= uop.sc;
	pg_ext.pr[nn].op.uop.prc <= uop.prc;
	pg_ext.pr[nn].op.uop.ms <= uop.ms;
	pg_ext.pr[nn].op.uop.Rm <= uop.Rm;
	pg_ext.pr[nn].op.uop.Rs4 <= uop.Rs4;
	pg_ext.pr[nn].op.uop.Rs3 <= uop.Rs3;
	pg_ext.pr[nn].op.uop.Rs2 <= uop.Rs2;
	pg_ext.pr[nn].op.uop.Rs1 <= uop.Rs1;
	pg_ext.pr[nn].op.uop.Rd <= uop.Rd;
	pg_ext.pr[nn].op.uop.vn <= uop.vn;
	pg_ext.pr[nn].op.uop.src <= uop.src;
	pg_ext.pr[nn].op.uop.dst <= uop.dst;
	pg_ext.pr[nn].op.uop.rmd <= uop.rmd;
	pg_ext.pr[nn].op.uop.op3 <= uop.op3;
	pg_ext.pr[nn].op.uop.func <= uop.func;
	pg_ext.pr[nn].op.uop.opcode <= nop ? fnNop() : uop.opcode;
	if (nop) begin
		pg_ext.pr[nn].stomped <= TRUE;
		pg_ext.pr[nn].op.uop.dst <= FALSE;
	end
	if (!nop && uop.x) begin
		if (uop.o)	// branches
			pg_ext.pr[nn].op.uop.imm <= cnst[63:0];
		else
			pg_ext.pr[nn].op.uop.imm <= {{32{cnst[31]}},cnst[31:0]};
	end
end
endtask

endmodule
