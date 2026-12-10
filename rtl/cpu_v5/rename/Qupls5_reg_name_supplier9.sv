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
// A bitmap of available registers is used, which is divided into four equal 
// parts. 
// One available register is selected "popped" from each part of the bitmap
// when needed using a find-first-one module.
// Freeing the register, a "push", is simple, the register is just marked
// available in the bitmap.
// 
// 4610 LUTs / 660 FFs / 0 BRAMs / 210 MHz (512 regs)
// 1953 LUTs / 229 FFs / 0 BRAMS / (128 regs)
// 1953 LUTs / 229 FFs / 0 BRAMS / (256 regs)
// 1700 LUTs / 250 FFs / 0 BRAMS / (256 arch regs, 1024 phys)
// 3200 LUTs / 400 FFs / 0 BRAMS / (328 arch regs, 1312 phys)
// ============================================================================
//
import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_reg_name_supplier9(rst,clk,en,alloc_chkpt,cndx,restore,miss_cp,
	aregno,tags2free,freevals,ns_alloc_req, ns_dstreg, ns_dstregv,avail,stall
);
parameter NFTAGS = 4;			// Number of register freed per clock.
parameter PREGS = Qupls5_pkg::PREGS;
parameter NCHECK = Qupls5_pkg::NCHECK;
input rst;
input clk;
input en;
input alloc_chkpt;
input checkpt_ndx_t cndx;
input restore;
input checkpt_ndx_t miss_cp;
input aregno_t [3:0] aregno;
input cpu_types_pkg::pregno_t [NFTAGS-1:0] tags2free;		// register tags to free
input [NFTAGS-1:0] freevals;					// bitmnask indicating which tags to free
input [3:0] ns_alloc_req;
output cpu_types_pkg::pregno_t [3:0] ns_dstreg;
output reg [3:0] ns_dstregv;
output reg [7:0] avail [0:PREGS/8-1];
output reg stall;											// stall enqueue while waiting for register availability

integer n1,n2,n3,n4,n5,n6,n7;
genvar g;

reg [7:0] avail2 [0:NCHECK-1][0:PREGS/8-1];
pregno_t [3:0] o;
reg [3:0] ov;
reg next_stall;
cpu_types_pkg::pregno_t [NFTAGS-1:0] rtags2free;
cpu_types_pkg::pregno_t [3:0] dstreg;
reg [3:0] dstregv;
reg [3:0] fpop = 4'd0;
reg stalla0 = 1'b0;
reg stalla1 = 1'b0;
reg stalla2 = 1'b0;
reg stalla3 = 1'b0;
reg [7:0] next_avail [0:PREGS/8-1];
reg [3:0] freevals1;
reg [$clog2(Qupls5_pkg::PREGS)-3:0] freeCnt;
reg [2:0] ffreeCnt;
reg [Qupls5_pkg::PREGS-1:0] next_toFreeList;
reg [Qupls5_pkg::PREGS-1:0] toFreeList;
reg [3:0] ffree;
reg [3:0] fpush;
reg [3:0] ovr;
reg [3:0] nofree;
reg restore1,restore2;
localparam MSB = $bits(aregno_t)-1;
localparam NFFO = (PREGS+7)/8;

always_ff @(posedge clk)
	restore1 <= restore;
always_comb
	restore2 = restore & ~restore1;

always_comb next_stall = stalla0|stalla1|stalla2|stalla3;
always_ff @(posedge clk) begin
	stall <= next_stall;
	dstregv <= ns_dstregv;
	dstreg <= ns_dstreg;
end
/*
always_comb
if (Qupls5_pkg::PREGS != 1312 && Qupls5_pkg::PREGS != 1024 && Qupls5_pkg::PREGS != 512 && Qupls5_pkg::PREGS != 256 && Qupls5_pkg::PREGS != 128) begin
	$display("Qupls5 CPU renamer: number of registers must be 128, 256, 512 or 1024");
	$finish;
end
*/

always_comb
begin
	// Not a stall if not allocating.
	// Stall if same register name choosen on more than one port. It means there
	// were not enough register names available.
	stalla0 = ((~avail[o[0][MSB+2:3]][o[0][2:0]]|nofree[0]) & ns_alloc_req[0]);// || (ns_alloc_req[0] && (o[0]==o[2] || o[0]==o[3] || o[0]==o[1]));
	stalla1 = ((~avail[o[1][MSB+2:3]][o[1][2:0]]|nofree[1]) & ns_alloc_req[1]);// || (ns_alloc_req[1] && (o[1]==o[2] || o[1]==o[3] || o[1]==o[0]));
	stalla2 = ((~avail[o[2][MSB+2:3]][o[2][2:0]]|nofree[2]) & ns_alloc_req[2]);// || (ns_alloc_req[2] && (o[2]==o[0] || o[2]==o[1] || o[2]==o[3]));
	stalla3 = ((~avail[o[3][MSB+2:3]][o[3][2:0]]|nofree[3]) & ns_alloc_req[3]);// || (ns_alloc_req[3] && (o[3]==o[0] || o[3]==o[1] || o[3]==o[2]));
	ov[0] = ((avail[o[0][MSB+2:3]][o[0][2:0]] & ns_alloc_req[0]) | (ovr[0] & ~en));
	ov[1] = ((avail[o[1][MSB+2:3]][o[1][2:0]] & ns_alloc_req[1]) | (ovr[1] & ~en));
	ov[2] = ((avail[o[2][MSB+2:3]][o[2][2:0]] & ns_alloc_req[2]) | (ovr[2] & ~en));
	ov[3] = ((avail[o[3][MSB+2:3]][o[3][2:0]] & ns_alloc_req[3]) | (ovr[3] & ~en));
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

generate begin : gAvail
case(Qupls5_pkg::PREGS)
/*
1024:
 begin
		wire [7:0] ffo [0:7];
		ffo144 uffo0 (.i({16'd0,avail[127:  0]}), .o(ffo[0]));
		ffo144 uffo1 (.i({16'd0,avail[255:128]}), .o(ffo[1]));
		ffo144 uffo2 (.i({16'd0,avail[383:256]}), .o(ffo[2]));
		ffo144 uffo3 (.i({16'd0,avail[511:384]}), .o(ffo[3]));
		ffo144 uffo4 (.i({16'd0,avail[639:512]}), .o(ffo[4]));
		ffo144 uffo5 (.i({16'd0,avail[767:640]}), .o(ffo[5]));
		ffo144 uffo6 (.i({16'd0,avail[895:768]}), .o(ffo[6]));
		ffo144 uffo7 (.i({16'd0,avail[1023:896]}), .o(ffo[7]));

		always_comb o[0] = ffo[0]==8'd255 ? {3'd4,ffo[4][6:0]}:{3'd0,ffo[0][6:0]};
		always_comb o[1] = ffo[1]==8'd255 ? {3'd5,ffo[5][6:0]}:{3'd1,ffo[1][6:0]};
		always_comb o[2] = ffo[2]==8'd255 ? {3'd6,ffo[6][6:0]}:{3'd2,ffo[2][6:0]};
		always_comb o[3] = ffo[3]==8'd255 ? {3'd7,ffo[7][6:0]}:{3'd3,ffo[3][6:0]};

		always_ff @(posedge clk)
		foreach (ns_dstreg[n1])
		begin
			ns_dstregv[n1] <= INV;
			ns_dstreg[n1] <= 10'd0;
			if (ns_alloc_req[n1]) begin
				ns_dstreg[n1] <= o[n1];
				ns_dstregv[n1] <= ov[n1];
			end
		end
	end
*/
// Each pair of registers has a pool of eight physical registers assigned to it
// for renaming.
default:
 begin
		wire [3:0] ffo0 [0:NFFO-1];
		wire [3:0] ffo1 [0:NFFO-1];
		wire [3:0] ffo2 [0:NFFO-1];
		wire [3:0] ffo3 [0:NFFO-1];

		for (g = 0; g < NFFO; g = g + 1) begin
			find_one8 uffo0 (.which(1), .i(avail[g]), .o(ffo0[g]));
			find_one8 uffo1 (.which(2), .i(avail[g]), .o(ffo1[g]));
			find_one8 uffo2 (.which(3), .i(avail[g]), .o(ffo2[g]));
			find_one8 uffo3 (.which(4), .i(avail[g]), .o(ffo3[g]));
		end

		always_comb o[0] = {aregno[0][MSB:1],ffo0[aregno[0][MSB:1]][2:0]};
		always_comb o[1] = {aregno[1][MSB:1],ffo1[aregno[1][MSB:1]][2:0]};
		always_comb o[2] = {aregno[2][MSB:1],ffo2[aregno[2][MSB:1]][2:0]};
		always_comb o[3] = {aregno[3][MSB:1],ffo3[aregno[3][MSB:1]][2:0]};
		always_comb nofree[0] = ffo0[aregno[0][MSB:1]]==4'd15;
		always_comb nofree[1] = ffo1[aregno[1][MSB:1]]==4'd15;
		always_comb nofree[2] = ffo2[aregno[2][MSB:1]]==4'd15;
		always_comb nofree[3] = ffo3[aregno[3][MSB:1]]==4'd15;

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
	end
// Each pair of registers has a pool of eight physical registers assigned to it
// for renaming.
/*
256:
	begin

		wire [7:0] ffo [0:3];
		ffo144 uffo0 (.i({16'd0,avail[127:  0]}), .o(ffo[0]));
		flo144 uffo1 (.i({16'd0,avail[127:  0]}), .o(ffo[1]));
		ffo144 uffo2 (.i({16'd0,avail[255:128]}), .o(ffo[2]));
		flo144 uffo3 (.i({16'd0,avail[255:128]}), .o(ffo[3]));

		always_comb o[0] = {1'd0,ffo[0][6:0]};
		always_comb o[1] = {1'd0,ffo[1][6:0]};
		always_comb o[2] = {1'd1,ffo[2][6:0]};
		always_comb o[3] = {1'd1,ffo[3][6:0]};

		always_ff @(posedge clk)
		for (n1 = 0; n1 < 4; n1 = n1 + 1)
		begin
			ns_dstregv[n1] <= INV;
			ns_dstreg[n1] <= 8'd0;
			if (ns_alloc_req[n1]) begin
				ns_dstreg[n1] <= o[n1];
				ns_dstregv[n1] <= ov[n1];
			end
		end

	end

128:
	begin
		wire [7:0] ffo [0:3];
		wire [127:0] excl0 = (128'd1 << ffo[0]);
		wire [127:0] excl1 = (128'd1 << ffo[1]);
		wire [127:0] excl2 = (128'd1 << ffo[2]);
		
		ffo144 uffo0 (.i({16'd0,avail[127:  0]}), .o(ffo[0]));
		ffo144 uffo1 (.i({16'd0,avail[127:  0]} & ~excl0), .o(ffo[1]));
		flo144 uffo2 (.i({16'd0,avail[127:  0]}), .o(ffo[2]));
		flo144 uffo3 (.i({16'd0,avail[127:  0]} & ~excl2), .o(ffo[3]));

		always_comb o[0] = ffo[0][6:0];
		always_comb o[1] = ffo[1][6:0];
		always_comb o[2] = ffo[2][6:0];
		always_comb o[3] = ffo[3][6:0];

		always_ff @(posedge clk)
		for (n1 = 0; n1 < 4; n1 = n1 + 1)
		begin
			ns_dstregv[n1] <= INV;
			ns_dstreg[n1] <= 7'd0;
			if (ns_alloc_req[n1]) begin
				ns_dstreg[n1] <= o[n1];
				ns_dstregv[n1] <= ov[n1];
			end
		end
	end
*/
endcase
end
endgenerate

// The following checks should always fail as it is not possible in properly
// running hardware to get the same register on a different port.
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

always_comb
begin
	if (restore2)
		next_avail = avail2[miss_cp];
	else
		next_avail = avail;

	if (ov[0] & en) next_avail[o[0][MSB+2:3]][o[0][2:0]] = 1'b0;
	if (ov[1] & en) next_avail[o[1][MSB+2:3]][o[1][2:0]] = 1'b0;
	if (ov[2] & en) next_avail[o[2][MSB+2:3]][o[2][2:0]] = 1'b0;
	if (ov[3] & en) next_avail[o[3][MSB+2:3]][o[3][2:0]] = 1'b0;

	if (fpush[0]) next_avail[rtags2free[0][MSB+2:3]][rtags2free[0][2:0]] = 1'b1;
	if (fpush[1]) next_avail[rtags2free[1][MSB+2:3]][rtags2free[1][2:0]] = 1'b1;
	if (fpush[2]) next_avail[rtags2free[2][MSB+2:3]][rtags2free[2][2:0]] = 1'b1;
	if (fpush[3]) next_avail[rtags2free[3][MSB+2:3]][rtags2free[3][2:0]] = 1'b1;

	// If there was a stall mark the register that were allocated as available.
	if (stall)
		for (n5 = 0; n5 < 4; n5 = n5 + 1)
			if (dstregv[n5])
				next_avail[dstreg[n5][MSB+2:3]][dstreg[n5][2:0]] = 1'b1;

end

// Freed tags cannot be reused for 15 clock cycles.
vtdl #(.WID($bits(cpu_types_pkg::pregno_t)), .DEP(16)) uaramp1 (.clk(clk), .ce(1'b1), .a(15), .d(tags2free[0]), .q(rtags2free[0]));
vtdl #(.WID($bits(cpu_types_pkg::pregno_t)), .DEP(16)) uaramp2 (.clk(clk), .ce(1'b1), .a(15), .d(tags2free[1]), .q(rtags2free[1]));
vtdl #(.WID($bits(cpu_types_pkg::pregno_t)), .DEP(16)) uaramp3 (.clk(clk), .ce(1'b1), .a(15), .d(tags2free[2]), .q(rtags2free[2]));
vtdl #(.WID($bits(cpu_types_pkg::pregno_t)), .DEP(16)) uaramp4 (.clk(clk), .ce(1'b1), .a(15), .d(tags2free[3]), .q(rtags2free[3]));
vtdl #(.WID(4), .DEP(16)) uaramp5 (.clk(clk), .ce(1'b1), .a(15), .d(freevals), .q(fpush));

always_ff @(posedge clk)
if (rst) begin
	// Mark architectural registers renamed according to a default pattern.
	// This much match the reset in the Qupls5_set_current_map() module.
	foreach (avail[n4])
		avail[n4] <= 8'hEE;
end
else
	avail <= next_avail;

always_ff @(posedge clk)
if (rst) begin
	for (n6 = 0; n6 < NCHECK; n6 = n6 + 1)
		for (n7 = 0; n7 < PREGS/8; n7 = n7 + 1)
			avail2[n6][n7] <= 8'hEE;
end
else begin
	if (alloc_chkpt)
		avail2[cndx] <= avail;
end

endmodule
