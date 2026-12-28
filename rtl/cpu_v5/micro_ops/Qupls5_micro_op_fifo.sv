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
// 17700 LUTs / 17200 FFs / 110 MHz
// ============================================================================

import const_pkg::*;
import Qupls5_pkg::*;

module Qupls5_micro_op_fifo(rst, clk, rd_en, wr_en, full, empty,
	uop, uop_count, branchmiss, stomp_moq2, pc_fet, pg_trn, pg_moq2,
	branch_resolved, live_stream, invalidate);
parameter MWIDTH = Qupls5_pkg::MWIDTH;
parameter MAX_MICROOPS = 8;
parameter MICROOPS_PER_INSTR = Qupls5_pkg::MICROOPS_PER_INSTR;
parameter MICROOP_CACHE_SIZE = 4;
parameter ROWS = 4;
input rst;
input clk;
// FIFO control and status
input wr_en;					// enable front-end micro-op FIFO write
input rd_en;					// enable pipeline segment #2 output (FIFO read)
output reg full;			// FIFO full status
output reg empty;			// FIFO empty status
// Incoming micro-ops and thier counts from extract stage
input Qupls5_pkg::micro_op_t [MICROOPS_PER_INSTR-1:0] uop [MWIDTH-1:0];
input [5:0] uop_count [0:MWIDTH-1];
input stomp_moq2;
input Qupls5_pkg::pc_address_ex_t pc_fet;
input Qupls5_pkg::pipeline_group_reg_t pg_trn;
output Qupls5_pkg::pipeline_group_reg_t pg_moq2;
input branch_resolved;
// Which instruction stream is the one in use.
input pc_stream_t live_stream;
input invalidate;			// invalidate the micro-op cache
input branchmiss;

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - 
// Variable type declarations.
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - 

// Types defined so an array can be put in a struct.
typedef logic [5:0] count_t [0:1];
typedef Qupls5_pkg::micro_op_t [MICROOPS_PER_INSTR-1:0] insn_t;
typedef struct packed {
	logic [1:0] row;
	logic tab;
	logic [3:0] col;
} cursor_t;

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - 
// Constants.
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - 

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - 
// Variables.
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - 

// Generic integers used in foreach() loops
integer n,n1,n2,n3,n4,n5,n6;

// FIFO memory
Qupls5_pkg::micro_op_t [15:0] mem [0:ROWS-1];
reg [7:0] count [0:ROWS-1];

// micro-ops selected from the cache destined for pipeline.
Qupls5_pkg::micro_op_t [3:0] iuop;

// FIFO controls
reg [5:0] cnt;			// number of items in fifo
cursor_t wr_ptr;
cursor_t rd_ptr,rd_ptr1,rd_ptr2,rd_ptr3,rd_ptr4;
reg [5:0] rstseq;

// Lets make sure our micro-op is sane. If it is too large it will take forever to
// compile and simulate.
always_comb
	if ($bits(Qupls5_pkg::micro_op_t) > 256) begin
		$display("Micro-op too large.");
		$finish;
	end


initial begin
	foreach (mem[n2])
		for(n3 = 0; n3 < 16; n3 = n3 + 1)
			mem[n2][n3] = Qupls5_pkg::fnUopNop();
end

// Setup the output pipeline register. Pass selected instructions down the pipe.
always_ff @(posedge clk)
if (rst) begin
	pg_moq2 <= {$bits(Qupls5_pkg::pipeline_group_reg_t){1'b0}};
	foreach(pg_moq2.pr[n1]) begin
		pg_moq2.pr[n1] <= fnROBNop();
		pg_moq2.pr[n1].done <= 2'b11;
	end
end
else begin
	if (rd_en) begin
		// If selected first cache line valid...
		pg_moq2.hdr.v <= VAL;//~miss;
		// ToDo: fix the following in the header.
		pg_moq2.hdr.ip.stream <= 7'd1;
//		if (stomp_moq2)
//			pg_moq2.hdr.v <= INV;
		foreach (pg_moq2.pr[n1]) begin
			pg_moq2.pr[n1] <= fnROBNop();
			pg_moq2.pr[n1].v <= VAL;
			pg_moq2.pr[n1].op.uop <= iuop[n1];	// copy selected micro-op into pipe reg.
			if (fnIsNop(iuop[n1])) begin
				pg_moq2.pr[n1].op.decbus.nop <= TRUE;
				pg_moq2.pr[n1].done <= 2'b11;
				pg_moq2.pr[n1].op.uop.dst <= FALSE;
			end
			else
				pg_moq2.pr[n1].done <= 2'b00;
		end
	end
end

always_comb
	full = cnt >= ROWS-1;
always_comb
	empty = cnt < 6'd2;

always_ff @(posedge clk)
if (rst) begin
	for (n2 = 0; n2 < ROWS; n2 = n2 + 1)
		for (n3 = 0; n3 < 16; n3 = n3 + 1)
			mem[n2][n2] <= Qupls5_pkg::fnUopNop();
end
else begin

	if (wr_en & rstseq[3]) begin
		mem[wr_ptr.row][0] <= uop[0][0];
		mem[wr_ptr.row][1] <= uop[0][1];
		mem[wr_ptr.row][2] <= uop[0][2];
		mem[wr_ptr.row][3] <= uop[0][3];
		mem[wr_ptr.row][4] <= uop[1][0];
		mem[wr_ptr.row][5] <= uop[1][1];
		mem[wr_ptr.row][6] <= uop[1][2];
		mem[wr_ptr.row][7] <= uop[1][3];

		mem[wr_ptr.row][8] <= uop[2][0];
		mem[wr_ptr.row][9] <= uop[2][1];
		mem[wr_ptr.row][10] <= uop[2][2];
		mem[wr_ptr.row][11] <= uop[2][3];
		mem[wr_ptr.row][12] <= uop[3][0];
		mem[wr_ptr.row][13] <= uop[3][1];
		mem[wr_ptr.row][14] <= uop[3][2];
		mem[wr_ptr.row][15] <= uop[3][3];

	end
	/*
	if (stomp_moq2 || ~rstseq[3]) begin
		mem[wr_ptr.row][0].opcode <= fnNop();
		mem[wr_ptr.row][1].opcode <= fnNop();
		mem[wr_ptr.row][2].opcode <= fnNop();
		mem[wr_ptr.row][3].opcode <= fnNop();
		mem[wr_ptr.row][4].opcode <= fnNop();
		mem[wr_ptr.row][5].opcode <= fnNop();
		mem[wr_ptr.row][6].opcode <= fnNop();
		mem[wr_ptr.row][7].opcode <= fnNop();

		mem[wr_ptr.row][8].opcode <= fnNop();
		mem[wr_ptr.row][9].opcode <= fnNop();
		mem[wr_ptr.row][10].opcode <= fnNop();
		mem[wr_ptr.row][11].opcode <= fnNop();
		mem[wr_ptr.row][12].opcode <= fnNop();
		mem[wr_ptr.row][13].opcode <= fnNop();
		mem[wr_ptr.row][14].opcode <= fnNop();
		mem[wr_ptr.row][15].opcode <= fnNop();
	end
	*/
end

always_ff @(posedge clk)
if (rst|branchmiss)
	rstseq <= 6'd1;
else begin
	if (wr_en)
		rstseq <= {rstseq,1'b1};
end
	
always_ff @(posedge clk)
begin
	if (rst)
		wr_ptr <= 6'd0;
	else if (wr_en && rstseq[3]) begin
		if (wr_ptr.row==ROWS-1)
			wr_ptr.row <= 4'd0;
		else
			wr_ptr.row <= wr_ptr.row + 2'd1;
	end
end

task tInc;
input cursor_t ptri;
output cursor_t ptro;
begin
	ptro = ptri;
	if (mem[ptri.row][ptri.col].last) begin
		ptro.col[1:0] = 2'b00;
		if (ptri.col[3:2]==2'd3) begin
			ptro.col[3:2] = 2'b00;
			if (ptri.row==ROWS-1)
				ptro.row = 3'd0;
			else
				ptro.row = ptri.row + 3'd1;
		end
		else
			ptro.col[3:2] = ptri.col[3:2] + 2'd1;
	end
	else
		ptro.col = ptri.col + 4'd1;
end
endtask

always_comb
begin
	tInc(rd_ptr,rd_ptr1);
	tInc(rd_ptr1,rd_ptr2);
	tInc(rd_ptr2,rd_ptr3);
	tInc(rd_ptr3,rd_ptr4);
end
	
always_ff @(posedge clk)
	if (rst)
		rd_ptr <= 6'd0;
	else if (rd_en && cnt > 4'd0)
		rd_ptr <= rd_ptr4;

always_comb
	if (rd_ptr.row > wr_ptr.row)
		cnt = wr_ptr.row + (ROWS - rd_ptr.row);
	else
		cnt = wr_ptr.row - rd_ptr.row;

always_comb iuop[0] = (cnt==4'd0 && rd_en) ? Qupls5_pkg::fnUopNop() : mem[rd_ptr.row][rd_ptr.col].v ? mem[rd_ptr.row][rd_ptr.col] : Qupls5_pkg::fnUopNop();
always_comb iuop[1] = (cnt==4'd0 && rd_en) ? Qupls5_pkg::fnUopNop() : mem[rd_ptr1.row][rd_ptr1.col].v ? mem[rd_ptr1.row][rd_ptr1.col] : Qupls5_pkg::fnUopNop();
always_comb iuop[2] = (cnt==4'd0 && rd_en) ? Qupls5_pkg::fnUopNop() : mem[rd_ptr2.row][rd_ptr2.col].v ? mem[rd_ptr2.row][rd_ptr2.col] : Qupls5_pkg::fnUopNop();
always_comb iuop[3] = (cnt==4'd0 && rd_en) ? Qupls5_pkg::fnUopNop() : mem[rd_ptr3.row][rd_ptr3.col].v ? mem[rd_ptr3.row][rd_ptr3.col] : Qupls5_pkg::fnUopNop();
			
endmodule

