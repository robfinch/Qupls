// ============================================================================
//        __
//   \\__/ o\    (C) 2024-2026  Robert Finch, Waterloo
//    \  __ /    All rights reserved.
//     \/_//     robfinch<remove>@finitron.ca
//       ||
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
// Allocate up to four registers per clock.
// We need to be able to free many more registers than are allocated in the 
// event of a pipeline flush. Normally up to four register values will be
// committed to the register file.
//
// 
// 4600 LUTs / 1950 FFs / 0 BRAMS / 90 MHz (160 regs) PACK_WHICH=1
// ============================================================================
//
import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_reg_name_supplier10(rst,clk,en,alloc_chkpt,cndx,restore,miss_cp,
	aregno,tags2free,ns_alloc_req, ns_dstreg, ns_dstregv,avail,stall
);
parameter PREGS = Qupls5_pkg::PREGS;		// number of physical registers
parameter NCHECK = Qupls5_pkg::NCHECK;	// number of checkpoints
parameter GBIT = 3;
// The free ramp is a delay before the register is marked available to 
// account for pipeline delays in logic. It shuold not need to be more than
// a cycle or two.
parameter FREERAMP_SIZE = 2;
// Packing the register allocation bits may make it possible for allocation 
// requests to be filled more easily leading to fewer CPU stalls. However,
// it cost more LUTs and some timing.
// Unpacked allocation bits assume that four rename registers are required
// and make it more difficult to fill the request.
parameter PACK_WHICH = 1;
localparam MSB = $bits(aregno_t)-1;
// Number of find-first-one units
localparam NFFO = (PREGS+15)/16;
input rst;
input clk;
input en;
input alloc_chkpt;
input checkpt_ndx_t cndx;
input restore;
input checkpt_ndx_t miss_cp;
input aregno_t [3:0] aregno;
input history_reg_map_t tags2free;		// register tags to free
input [3:0] ns_alloc_req;
output cpu_types_pkg::pregno_t [3:0] ns_dstreg;
output reg [3:0] ns_dstregv;
output reg [15:0] avail [0:PREGS/16-1];
output reg stall;											// stall enqueue while waiting for register availability

integer n1,n2,n3,n4,n5,n6,n7,n8;
genvar g;

reg [15:0] avail2 [0:NCHECK-1][0:PREGS/16-1];
pregno_t [3:0] o;
reg [3:0] ov;
reg next_stall;
history_reg_map_t rtags2free;
cpu_types_pkg::pregno_t [3:0] dstreg;
reg [3:0] dstregv;
cpu_types_pkg::pregno_t [3:0] prev_dstreg;
reg [3:0] prev_dstregv;
reg [3:0] fpop = 4'd0;
reg stalla0 = 1'b0;
reg stalla1 = 1'b0;
reg stalla2 = 1'b0;
reg stalla3 = 1'b0;
reg [15:0] next_avail [0:PREGS/16-1];
reg [$clog2(Qupls5_pkg::PREGS)-3:0] freeCnt;
reg [2:0] ffreeCnt;
reg [Qupls5_pkg::PREGS-1:0] next_toFreeList;
reg [Qupls5_pkg::PREGS-1:0] toFreeList;
reg [3:0] ffree;
reg [3:0] fpush;
reg [3:0] ovr;
reg [3:0] nofree;
reg restore1,restore2;

`ifndef SYNTHESIS
always_comb
	if (FREERAMP_SIZE > 7 || FREERAMP_SIZE < 1) begin
		$display("Qupls5: bad size for FREERAMP in name supplier, limit 1 to 7");
		$finish;
	end
`endif

`ifndef SYNTHESIS
always_ff @(posedge clk) if (stalla0) $display("Q+ name supplier: waiting for r%0d availability.", aregno[0]);
always_ff @(posedge clk) if (stalla1) $display("Q+ name supplier: waiting for r%0d availability.", aregno[1]);
always_ff @(posedge clk) if (stalla2) $display("Q+ name supplier: waiting for r%0d availability.", aregno[2]);
always_ff @(posedge clk) if (stalla3) $display("Q+ name supplier: waiting for r%0d availability.", aregno[3]);
always_ff @(posedge clk)
	if ((ns_alloc_req & ~nofree)==ns_alloc_req) begin
		for (n8 = 0; n8 < $size(ov); n8 = n8 + 1)
			if (ov[n8] & en) $display("Q+ name supplier: renamed a%0d to p%0d", aregno[n8], ns_dstreg[n8]);
	end
`endif

always_ff @(posedge clk)
	restore1 <= restore;
always_comb
	restore2 = restore & ~restore1;

always_comb next_stall = stalla0|stalla1|stalla2|stalla3;
always_comb begin
	stall = next_stall;
	dstregv = ns_dstregv;
	dstreg = ns_dstreg;
end
/*
always_comb
if (Qupls5_pkg::PREGS != 1312 && Qupls5_pkg::PREGS != 1024 && Qupls5_pkg::PREGS != 512 && Qupls5_pkg::PREGS != 256 && Qupls5_pkg::PREGS != 128) begin
	$display("Qupls5 CPU renamer: number of registers must be 128, 256, 512 or 1024");
	$finish;
end
*/
// fix combo loop
always_comb
begin
	// Not a stall if not allocating.
	// Stall if same register name choosen on more than one port. It means there
	// were not enough register names available.
	stalla0 = ((~avail[o[0][MSB+2:GBIT+1]][o[0][GBIT:0]]|nofree[0]) & ns_alloc_req[0]);// || (ns_alloc_req[0] && (o[0]==o[2] || o[0]==o[3] || o[0]==o[1]));
	stalla1 = ((~avail[o[1][MSB+2:GBIT+1]][o[1][GBIT:0]]|nofree[1]) & ns_alloc_req[1]);// || (ns_alloc_req[1] && (o[1]==o[2] || o[1]==o[3] || o[1]==o[0]));
	stalla2 = ((~avail[o[2][MSB+2:GBIT+1]][o[2][GBIT:0]]|nofree[2]) & ns_alloc_req[2]);// || (ns_alloc_req[2] && (o[2]==o[0] || o[2]==o[1] || o[2]==o[3]));
	stalla3 = ((~avail[o[3][MSB+2:GBIT+1]][o[3][GBIT:0]]|nofree[3]) & ns_alloc_req[3]);// || (ns_alloc_req[3] && (o[3]==o[0] || o[3]==o[1] || o[3]==o[2]));
	ov[0] = ((avail[o[0][MSB+2:GBIT+1]][o[0][GBIT:0]] & ns_alloc_req[0]) | (ovr[0] & ~en));
	ov[1] = ((avail[o[1][MSB+2:GBIT+1]][o[1][GBIT:0]] & ns_alloc_req[1]) | (ovr[1] & ~en));
	ov[2] = ((avail[o[2][MSB+2:GBIT+1]][o[2][GBIT:0]] & ns_alloc_req[2]) | (ovr[2] & ~en));
	ov[3] = ((avail[o[3][MSB+2:GBIT+1]][o[3][GBIT:0]] & ns_alloc_req[3]) | (ovr[3] & ~en));
end

// Do not do a pop if stalling on another slot.
// Do a pop only if allocating
always_comb fpop[0] = (ns_alloc_req[0] & en & ~next_stall) | (ns_alloc_req[0] & stalla0);
always_comb fpop[1] = (ns_alloc_req[1] & en & ~next_stall) | (ns_alloc_req[1] & stalla1);
always_comb fpop[2] = (ns_alloc_req[2] & en & ~next_stall) | (ns_alloc_req[2] & stalla2);
always_comb fpop[3] = (ns_alloc_req[3] & en & ~next_stall) | (ns_alloc_req[3] & stalla3);

always_ff @(posedge clk)
if (rst)
	ovr <= 4'h0;
else begin
	if (en)
		ovr <= 4'h0;
	else
		ovr <= ov;
end

wire [4:0] ffo0 [0:NFFO-1];
wire [4:0] ffo1 [0:NFFO-1];
wire [4:0] ffo2 [0:NFFO-1];
wire [4:0] ffo3 [0:NFFO-1];
integer which1,which2,which3;

// Detect which register requests are in the same group. If the register requests
// are in different groups then earlier bits can be tested for in the find-first-
// one. This increases the chance that the request can be supplied.
reg a0eqa1,a0eqa2,a0eqa3;
reg a1eqa2,a1eqa3;
ref a2eqa3;

always_comb a0eqa1 = (((aregno[0]^aregno[1]) & 8'hfc)==8'h00) & ns_alloc_req[0] & ns_alloc_req[1];
always_comb a0eqa2 = (((aregno[0]^aregno[2]) & 8'hfc)==8'h00) & ns_alloc_req[0] & ns_alloc_req[2];
always_comb a0eqa3 = (((aregno[0]^aregno[3]) & 8'hfc)==8'h00) & ns_alloc_req[0] & ns_alloc_req[3];
always_comb a1eqa2 = (((aregno[1]^aregno[2]) & 8'hfc)==8'h00) & ns_alloc_req[1] & ns_alloc_req[2];
always_comb a1eqa3 = (((aregno[1]^aregno[3]) & 8'hfc)==8'h00) & ns_alloc_req[1] & ns_alloc_req[3];
always_comb a2eqa3 = (((aregno[2]^aregno[3]) & 8'hfc)==8'h00) & ns_alloc_req[2] & ns_alloc_req[3];

generate begin : gWhich
	if (PACK_WHICH)
		always_comb
		begin
			if (!a0eqa1)
				which1 = 1;
			else
				which1 = 2;
			if (!a0eqa1 && !a0eqa2)
				which2 = 1;
			else if (!a0eqa1 || !a0eqa2)
				which2 = 2;
			else
				which2 = 3;
			which3 = 4;
			/*
			case ({2'b0,a0eqa1}+{2'b0,a0eqa2}+{2'b0,a0eqa3}+{2'b0,a1eqa2}+{2'b0,a1eqa3}+{2'b0,a2eqa3})
			3'd0:	which3 = 1;
			3'd1:	which3 = 2;
			3'd2:	which3 = 3;
			3'd3:	which3 = 3;
			3'd4:	which3 = 4;
			3'd5:	which3 = 4;
			3'd6:	which3 = 4;
			3'd7:	which3 = 4;
			endcase
			*/
		end
	else
		always_comb begin
			which1 = 2;
			which2 = 3;
			which3 = 4;
		end
end
endgenerate

generate begin : gFFO
for (g = 0; g < NFFO; g = g + 1) begin
	find_one16 uffo0 (.which(1), .i(avail[g]), .o(ffo0[g]));
	find_one16 uffo1 (.which(which1), .i(avail[g]), .o(ffo1[g]));
	find_one16 uffo2 (.which(which2), .i(avail[g]), .o(ffo2[g]));
	find_one16 uffo3 (.which(which3), .i(avail[g]), .o(ffo3[g]));
end
end
endgenerate

always_comb o[0] = {aregno[0][MSB:2],ffo0[aregno[0][MSB:2]][GBIT:0]};
always_comb o[1] = {aregno[1][MSB:2],ffo1[aregno[1][MSB:2]][GBIT:0]};
always_comb o[2] = {aregno[2][MSB:2],ffo2[aregno[2][MSB:2]][GBIT:0]};
always_comb o[3] = {aregno[3][MSB:2],ffo3[aregno[3][MSB:2]][GBIT:0]};
always_comb nofree[0] = ffo0[aregno[0][MSB:2]]==5'd31;
always_comb nofree[1] = ffo1[aregno[1][MSB:2]]==5'd31;
always_comb nofree[2] = ffo2[aregno[2][MSB:2]]==5'd31;
always_comb nofree[3] = ffo3[aregno[3][MSB:2]]==5'd31;

always_comb//ff @(posedge clk)
foreach (ns_dstreg[n1])
begin
	ns_dstregv[n1] = INV;
	ns_dstreg[n1] = 9'd0;
	if (ns_alloc_req[n1]) begin
		ns_dstreg[n1] = o[n1];
		ns_dstregv[n1] = ov[n1];
	end
end

// The following checks should always fail as it is not possible in properly
// running hardware to get the same register on a different port.
`ifndef SYNTHESIS
always_comb
if (0) begin
	if (o[0]==o[1] || o[0]==o[2] || o[0]==o[3]) begin
		$display("Qupls5 CPU: matching rename registers");
		$finish;
	end
	if (o[1]==o[2] || o[1]==o[3]) begin
		$display("Qupls5 CPU: matching rename registers");
		$finish;
	end
	if (o[2]==o[3]) begin
		$display("Qupls5 CPU: matching rename registers");
		$finish;
	end
end
`endif

always_comb
begin
	if (restore2)
		next_avail = avail2[miss_cp];
	else
		next_avail = avail;

	// Mark registers used only if all allocation requests can be full-filled.
	if (((ns_alloc_req & ~nofree)==ns_alloc_req) && en) begin
		if (ov[0]) next_avail[o[0][MSB+2:GBIT+1]][o[0][GBIT:0]] = 1'b0;
		if (ov[1]) next_avail[o[1][MSB+2:GBIT+1]][o[1][GBIT:0]] = 1'b0;
		if (ov[2]) next_avail[o[2][MSB+2:GBIT+1]][o[2][GBIT:0]] = 1'b0;
		if (ov[3]) next_avail[o[3][MSB+2:GBIT+1]][o[3][GBIT:0]] = 1'b0;
	end

	for (n5 = 0; n5 < NFFO; n5 = n5 + 1)
		next_avail[n5] = next_avail[n5] | 16'(rtags2free.ma >> {n5,4'd0});
	/*
	if (fpush[0]) next_avail[rtags2free[0][MSB+2:GBIT+1]][rtags2free[0][GBIT:0]] = 1'b1;
	if (fpush[1]) next_avail[rtags2free[1][MSB+2:GBIT+1]][rtags2free[1][GBIT:0]] = 1'b1;
	if (fpush[2]) next_avail[rtags2free[2][MSB+2:GBIT+1]][rtags2free[2][GBIT:0]] = 1'b1;
	if (fpush[3]) next_avail[rtags2free[3][MSB+2:GBIT+1]][rtags2free[3][GBIT:0]] = 1'b1;
	*/
	// If there was a stall mark the register that were allocated as available.
	/*
	if (stall)
		for (n5 = 0; n5 < 4; n5 = n5 + 1)
			if (dstregv[n5])
				next_avail[dstreg[n5][MSB+2:GBIT+1]][dstreg[n5][GBIT:0]] = 1'b1;
	*/
end

// Freed tags cannot be reused for 2 clock cycles to allow time for logic to
// catch up. Tags are scheduled for reuse at commit time.
vtdl #(.WID($bits(history_reg_map_t)), .DEP(8)) uaramp1 (.clk(clk), .ce(1'b1), .a(FREERAMP_SIZE), .d(tags2free), .q(rtags2free));

`ifndef SYNTHESIS
always_ff @(posedge clk)
begin
  if (|tags2free) $display("Q+ freeing %h", tags2free);
	if (((ns_alloc_req & ~nofree)==ns_alloc_req) && |ns_alloc_req) begin
		$write("Avail=");
		for (n2 = 0; n2 < PREGS/16; n2 = n2 + 1) begin
			$write("%h_",avail[n2]);
		end
		$display(" ");
	end
end
`endif

always_ff @(posedge clk)
if (rst) begin
	// Mark architectural registers renamed according to a default pattern.
	// This much match the reset in the Qupls5_set_current_map() module.
	foreach (avail[n4])
		avail[n4] <= 16'hEEEE;
end
else
	avail <= next_avail;

always_ff @(posedge clk)
if (rst) begin
	for (n6 = 0; n6 < NCHECK; n6 = n6 + 1)
		for (n7 = 0; n7 < PREGS/16; n7 = n7 + 1)
			avail2[n6][n7] <= 16'hEEEE;
end
else begin
	if (alloc_chkpt)
		avail2[cndx] <= avail;
end

endmodule
