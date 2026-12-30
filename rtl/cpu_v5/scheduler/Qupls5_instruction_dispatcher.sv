// ============================================================================
//        __
//   \\__/ o\    (C) 2024-2026  Robert Finch, Waterloo
//    \  __ /    All rights reserved.
//     \/_//     robfinch<remove>@finitron.ca
//       ||
//
// Qupls5_instruction_dispatcher.sv
//	- search ROB for instructions with valid physical registers that are 
//    ready to be dispatched.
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
// Qupls5_instruction_dispatch.sv:
//
// Only dispatches up to the limit of the number of functional units of a
// given type. For example there is only one flow control unit, so dispatch
// will not try and dispatch two flow controls in the same cycle.
//
// 2200 LUTs / 2400 FFs / 205 MHz (old)
// 24700 LUTs / 3120 FFs / 75 MHz
// 28100 LUTs / 3100 FFs / 72 MHz (newest)
// ============================================================================

import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_instruction_dispatcher(rst, clk, regFPCSR, pgh, head, rob, stomp,
	rse_busy, rse_o, rob_dispatched_o, rob_unimplemented_o);
parameter DISPATCH_COUNT=6;
parameter MWIDTH=Qupls5_pkg::MWIDTH;
parameter SUPPORT_XPIPE = {Qupls5_pkg::SUPPORT_XPIPE5,Qupls5_pkg::SUPPORT_XPIPE4,Qupls5_pkg::SUPPORT_XPIPE3,
	Qupls5_pkg::SUPPORT_XPIPE2,Qupls5_pkg::SUPPORT_XPIPE1,Qupls5_pkg::SUPPORT_XPIPE0};
parameter SUPPORT_CAPABILITIES = Qupls5_pkg::SUPPORT_CAPABILITIES;
parameter SUPPORT_VECTOR = Qupls5_pkg::SUPPORT_VECTOR;
parameter ROB_ENTRIES = Qupls5_pkg::ROB_ENTRIES;
parameter NRSE = Qupls5_pkg::NRSE;
input rst;
input clk;
input aregno_t regFPCSR;
input Qupls5_pkg::pipeline_group_hdr_t [ROB_ENTRIES/MWIDTH-1:0] pgh;
input rob_ndx_t [7:0] head;
input Qupls5_pkg::rob_entry_t [ROB_ENTRIES-1:0] rob;
input [Qupls5_pkg::ROB_ENTRIES-1:0] stomp;
input [NRSE-1:0] rse_busy [0:5];
output Qupls5_pkg::reservation_station_entry_t [DISPATCH_COUNT-1:0] rse_o;
output Qupls5_pkg::rob_bitmask_t rob_dispatched_o;
output Qupls5_pkg::rob_bitmask_t rob_unimplemented_o;

typedef struct packed
{
	reg occupied;
	reg [7:0] rob;
	reg [2:0] rse;
	reg [2:0] fu;
} cpy_t;

genvar g;
integer nn,mm,pipe;
rob_bitmask_t has_previous_memop;
Qupls5_pkg::reservation_station_entry_t [Qupls5_pkg::ROB_ENTRIES:0] rse;
Qupls5_pkg::rob_bitmask_t rob_dispatched, rob_dispatched2, rob_unimplemented;
cpy_t [DISPATCH_COUNT-1:0] cpy;
reg [5:0] branchno;
Qupls5_pkg::rob_bitmask_t [DISPATCH_COUNT-1:0] pipe_select;
reg [5:0] rob_sel [0:DISPATCH_COUNT-1];
reg [5:0] rob_sel2 [0:DISPATCH_COUNT-1];
reg [NRSE-1:0] rse_busy2 [0:5];
reg [NRSE-1:0] rse_busy3 [0:5];
reg [NRSE-1:0] rse_busy4 [0:5];

always_comb
begin
	rob_dispatched = {$bits(Qupls5_pkg::rob_bitmask_t){1'b0}};
	rob_unimplemented = {$bits(Qupls5_pkg::rob_bitmask_t){1'b0}};
	foreach (rse[nn])
		rse[nn] = {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};

	foreach (cpy[nn]) begin
		cpy[nn].occupied = FALSE;
		cpy[nn].rse = 3'd7;
		cpy[nn].rob = rob_ndx_t'(8'd63);
		cpy[nn].fu = 3'd7;
	end

	foreach(rob_sel[nn])
		rob_sel[nn] = 8'd63;
	foreach(pipe_select[nn])
		pipe_select[nn] = {$bits(Qupls5_pkg::rob_bitmask_t){1'b0}};
	rse_busy2 = rse_busy;

	for (nn = 0; nn < $size(rob); nn = nn + 1) begin
		// If valid ...
		if (rob[nn].dispatchable &&
			// and was not dispatched in the last cycle
			// It takes a clock cycle to set flags.
			!rob_dispatched_o[nn] &&
			!rob_dispatched2[nn]
		) begin
			for (mm = 0; mm < NRSE; mm = mm + 1)
				for (pipe = 0; pipe < $size(pipe_select); pipe = pipe + 1)
					if ((rob[nn].op.decbus.expipe[pipe] & SUPPORT_XPIPE[pipe]) &&
						!rob_dispatched[nn] &&
					 	!rse_busy2[pipe][mm] &&
					 	!rse_busy3[pipe][mm] &&
					 	!rse_busy4[pipe][mm] &&
						pipe_select[pipe]=={$bits(Qupls5_pkg::rob_bitmask_t){1'b0}}) begin
						if (rob[nn].op.decbus.mem || pipe==3'd4 || pipe==3'd5) begin
							if (!has_previous_memop[nn]) begin
								pipe_select[pipe][nn] = TRUE;
								rse_busy2[pipe][mm] = TRUE;
								if (!cpy[pipe].occupied) begin
									cpy[pipe].occupied = TRUE;
									cpy[pipe].rob = nn;
									cpy[pipe].rse = pipe;
									cpy[pipe].fu = pipe;
									rob_dispatched[nn] = TRUE;
									break;
								end
							end
						end
						else begin
							pipe_select[pipe][nn] = TRUE;
							rse_busy2[pipe][mm] = TRUE;
							if (!cpy[pipe].occupied) begin
								cpy[pipe].occupied = TRUE;
								cpy[pipe].rob = nn;
								cpy[pipe].rse = pipe;
								cpy[pipe].fu = pipe;
								rob_dispatched[nn] = TRUE;
								break;
							end
						end
					end
			// Ensure instruction is supported in a pipe somewhere.
			// Mark the instruction as unimplemented if not supported in any pipe.
			if ((rob[nn].op.decbus.expipe & SUPPORT_XPIPE)==6'd0)	begin	// Is it supported?
				rob_unimplemented[nn] = TRUE;
				rob_dispatched[nn] = VAL;
			end
		end
		else
			for (pipe = 0; pipe < $size(pipe_select); pipe = pipe + 1)
				pipe_select[pipe][nn] = FALSE;
		
		foreach (rob[nn])
			tLoadRse(nn,nn);
	end
end

always_ff @(posedge clk)
if (rst)
	foreach(rse_busy3[mm])
		rse_busy3[mm] <= {NRSE{1'h0}};
else
	rse_busy3 <= rse_busy2;

always_ff @(posedge clk)
if (rst)
	foreach(rse_busy4[mm])
		rse_busy4[mm] <= {NRSE{1'h0}};
else
	rse_busy4 <= rse_busy3;

always_ff @(posedge clk)
if (rst)
	branchno <= 6'd0;
else begin
	foreach (rse_o[mm])
		if (rse_o[mm].v) begin
			if (rse_o[mm].fclass==3'd3)
				branchno <= branchno + 6'd1;
		end
end

always_ff @(posedge clk)
if (rst) begin
	foreach (rse_o[mm])
		rse_o[mm] <= {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};
end
else begin
	foreach (rse_o[mm])
		rse_o[mm] <= {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};
	foreach (cpy[mm]) begin
		if (cpy[mm].fu!=3'd7) begin
			rse_o[cpy[mm].rse] <= rse[cpy[mm].rob];
			rse_o[cpy[mm].rse].funcunit <= cpy[mm].fu;
		end
	end
end
always_ff @(posedge clk)
	rob_dispatched_o <= rob_dispatched;
always_ff @(posedge clk)
	rob_dispatched2 <= rob_dispatched_o;
always_ff @(posedge clk)
	rob_unimplemented_o <= rob_unimplemented;

Qupls5_has_previous_memop uhpmo1
(
	.rob(rob),
	.seq(1'b1),
	.has_previous_memop(has_previous_memop)
);

task tLoadRse;
input integer kk;
input cpu_types_pkg::rob_ndx_t nn;
integer xx,mm;
begin
	mm = rob[nn].pghn;
	rse[kk] = {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};
	rse[kk].v = rob_dispatched[nn];
	rse[kk].exc = rob[nn].exc;
	rse[kk].excv = rob[nn].excv;
	rse[kk].om = rob[nn].om;
	rse[kk].rm = rob[nn].rm;
	rse[kk].pc = pgh[mm].ip;
	rse[kk].pc.cap.address = rob[nn].op.uop.ip;
	rse[kk].prc = rob[nn].op.decbus.prc;
	rse[kk].cndx = pgh[mm].cndx;
	rse[kk].rndx = nn;
	rse[kk].irq_sn = pgh[mm].irq_sn;
	rse[kk].aRd = rob[nn].op.uop.Rd;
	rse[kk].aRdv = rob[nn].op.decbus.Rdv;
	rse[kk].nRd = rob[nn].op.nRd;
	rse[kk].we = rob[nn].op.decbus.we;
	rse[kk].fclass = rob[nn].op.decbus.fclass;
	rse[kk].vcount = rob[nn].op.decbus.vlen;
	// mem specific
	rse[kk].virt2phys = rob[nn].op.decbus.v2p;
	rse[kk].load = rob[nn].op.decbus.load|rob[nn].op.decbus.loadz|rob[nn].op.decbus.vload;
	rse[kk].store = rob[nn].op.decbus.store|rob[nn].op.decbus.vstore;
	rse[kk].amo = rob[nn].op.decbus.amo;
	rse[kk].vls = rob[nn].op.decbus.vload|rob[nn].op.decbus.vload_ndx|rob[nn].op.decbus.vstore|rob[nn].op.decbus.vstore_ndx;
	rse[kk].vlsndx = rob[nn].op.decbus.vload_ndx|rob[nn].op.decbus.vstore_ndx;
	rse[kk].mem = rob[nn].op.decbus.mem;
	// branch specific
	rse[kk].bt = rob[nn].op.bt;
	rse[kk].bcc = rob[nn].op.decbus.br;
	rse[kk].ibcc = rob[nn].op.decbus.ibr;
	rse[kk].dbcc = rob[nn].op.decbus.dbr;
//s	rse[kk].bcc_reg = rob[nn].op.decbus.br & rob[nn].op.decbus.br_reg;
	rse[kk].mbcc = rob[nn].op.decbus.br & rob[nn].op.uop.opcode==Qupls5_pkg::OP_MBCC;
	rse[kk].cjb = rob[nn].op.decbus.cjb;
	rse[kk].bsr = rob[nn].op.decbus.bsr;
	rse[kk].jsr = rob[nn].op.decbus.jsr;
	rse[kk].bra = rob[nn].op.decbus.bra;
	rse[kk].jmp = rob[nn].op.decbus.jmp;
	rse[kk].sys = rob[nn].op.decbus.sys;
	rse[kk].smij = rob[nn].op.decbus.smij;
	if (rob[nn].op.decbus.cpytgt|stomp[nn]) begin
		rse[kk].copydst = 8'hFF;
		rse[kk].uop = fnUopNop();
		rse[kk].store = FALSE;
		for (xx = 0; xx < 6; xx = xx + 1) begin
			rse[kk].arg[xx].v = VAL;
			rse[kk].arg[xx].aRnv = INV;
			rse[kk].arg[xx].pRn = 10'd0;
//					rse[kk].argH[xx].v = VAL;
		end
		if (SUPPORT_CAPABILITIES) begin
			rse[kk].cap_arg.v <= VAL;
			rse[kk].cap_arg.aRnv <= INV;
		end
	end
	else begin
		rse[kk].copydst = 8'h00;
		rse[kk].uop = rob[nn].op.uop;
		rse[kk].store = rob[nn].op.decbus.store;
		rse[kk].rext = rob[nn].op.decbus.rext;

		rse[kk].ready = rob[nn].argA_v & rob[nn].argB_v & rob[nn].argC_v &
			rob[nn].argD_v & rob[nn].argT_v & rob[nn].argDRM_v;
		rse[kk].arg[0].v = rob[nn].argA_v;
		rse[kk].arg[1].v = rob[nn].argB_v;
		rse[kk].arg[2].v = rob[nn].argC_v;
		rse[kk].arg[3].v = rob[nn].argD_v;
		rse[kk].arg[4].v = rob[nn].argT_v;
		rse[kk].arg[5].v = rob[nn].argDRM_v;
		rse[kk].arg[0].aRnv = rob[nn].op.uop.src[0];
		rse[kk].arg[1].aRnv = rob[nn].op.uop.src[1];
		rse[kk].arg[2].aRnv = rob[nn].op.uop.src[2];
		rse[kk].arg[3].aRnv = rob[nn].op.uop.src[4];
		rse[kk].arg[4].aRnv = rob[nn].op.uop.src[3];
		rse[kk].arg[5].aRnv = rob[nn].op.uop.src[5];
		
		rse[kk].arg[0].aRn = rob[nn].op.uop.Rs1;
		rse[kk].arg[1].aRn = rob[nn].op.uop.Rs2;
		rse[kk].arg[2].aRn = rob[nn].op.uop.Rs3;
		rse[kk].arg[3].aRn = rob[nn].op.uop.Rs4;
		rse[kk].arg[4].aRn = rob[nn].op.uop.Rd;
		rse[kk].arg[5].aRn = 8'd39;

		rse[kk].arg[0].z = rob[nn].op.decbus.Rs1z;
		rse[kk].arg[1].z = rob[nn].op.decbus.Rs2z;
		rse[kk].arg[2].z = rob[nn].op.decbus.Rs3z;
		rse[kk].arg[3].z = rob[nn].op.Rs4z;
		rse[kk].arg[4].z = FALSE;
		rse[kk].arg[5].z = FALSE;

		rse[kk].arg[0].pRn = rob[nn].op.pRs1;
		rse[kk].arg[1].pRn = rob[nn].op.pRs2;
		rse[kk].arg[2].pRn = rob[nn].op.pRs3;
		rse[kk].arg[3].pRn = rob[nn].op.pRs4;
		rse[kk].arg[4].pRn = rob[nn].op.pRd;
		rse[kk].arg[5].pRn = rob[nn].op.pDRM;
		/*
		rse[kk].argAh_v = !rob[nn].op.decbus.b128;
		rse[kk].argBh_v = !rob[nn].op.decbus.b128;
		rse[kk].argCh_v = !rob[nn].op.decbus.b128;
		*/
		if (SUPPORT_CAPABILITIES) begin
			rse[kk].cap_arg.v <= rob[nn].argA_v;
			rse[kk].cap_arg.aRnv = rob[nn].op.uop.src[0];
			rse[kk].cap_arg.aRn = rob[nn].op.uop.Rs1;
			rse[kk].cap_arg.z = rob[nn].op.decbus.Rs1z;
			rse[kk].cap_arg.pRn = rob[nn].op.pRs1;
		end
	end
	rse[kk].arg[3].aRnv = rob[nn].op.uop.src[3];
	rse[kk].arg[3].v = rob[nn].argT_v;
	/*
	if (!rob[nn].argAh_v) begin rse[kk].argAh[8:0] = rob[nn].op.pRs1; rse[kk].argA[23:16] = rob[nn].op.uop.Rs1; end
	if (!rob[nn].argBh_v) begin rse[kk].argBh[8:0] = rob[nn].op.pRs2; rse[kk].argB[23:16] = rob[nn].op.uop.Rs2; end
	if (!rob[nn].argCh_v) begin rse[kk].argCh[8:0] = rob[nn].op.pRs3; rse[kk].argC[23:16] = rob[nn].op.uop.Rs3; end
	if (!rob[nn].argDh_v) begin rse[kk].argDh[8:0] = rob[nn].op.pRd; rse[kk].argD[23:16] = rob[nn].op.uop.Rd; end
	*/
//	rse[kk].argI = rob[nn].op.decbus.has_immb ? rob[nn].op.decbus.immb : rob[nn].op.decbus.immc;
	rse[kk].argI = rob[nn].op.uop.imm;
	if (rob[nn].op.decbus.has_imma) begin
		rse[kk].arg[0].is_const = TRUE;
		rse[kk].arg[0].val = rob[nn].op.decbus.imma;
	end
	if (rob[nn].op.decbus.has_immb) begin
		rse[kk].arg[1].is_const = TRUE;
		rse[kk].arg[1].val = rob[nn].op.decbus.immb;
	end
	if (rob[nn].op.decbus.has_immc) begin
		rse[kk].arg[2].is_const = TRUE;
		rse[kk].arg[2].val = rob[nn].op.decbus.immc;
	end
	if (rob[nn].op.decbus.has_immd) begin
		rse[kk].arg[4].is_const = TRUE;
		rse[kk].arg[4].val = rob[nn].op.decbus.immd;
	end
	if (rob[nn].op.decbus.fclass==3'd3)
		rse[kk].laneno = branchno;
//	rse[kk].funcunit = 4'd15;???
	rse[kk].arg[3].z = FALSE;
	rse[kk].arg[3].aRn = 8'd0;
	rse[kk].arg[3].is_const = TRUE;
	rse[kk].arg[3].val = value_zero;
end
endtask

endmodule
