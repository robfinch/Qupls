// ============================================================================
//        __
//   \\__/ o\    (C) 2025-2026  Robert Finch, Waterloo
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
//
// ============================================================================
//
import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_expipe45_sm(rst, clk, stall, rse_i, rse_o, agen_rse, adrv, agen_v,
	ld_adr, clr_agen_rse, tlb_v, done64, done, done_wait, rob_done, tlb_done);
input rst;
input clk;
output stall;
input Qupls5_pkg::reservation_station_entry_t rse_i;
output Qupls5_pkg::reservation_station_entry_t rse_o;
input Qupls5_pkg::reservation_station_entry_t agen_rse;
output reg adrv;
output reg agen_v;
output ld_adr;
output clr_agen_rse;
input tlb_v;
input done64;
output reg done;
output done_wait;
input Qupls5_pkg::rob_bitmask_t rob_done;
output tlb_done;

typedef enum logic [3:0] {
	WAIT_FOR_OP 	= 4'd0,
	WAIT_FOR_DONE = 4'd1,
	DONE_WAIT 		= 4'd2,
	CLEAR_RSE 		= 4'd3,
	RSE_CLEARED 	= 4'd4,
	MEM_START 		= 4'd5,
	MEM1 					= 4'd6,
	MEM_LDA 			= 4'd7,
	MEM_WAIT_FOR_DONE = 4'd8,
	GO_WAIT = 4'd9
} state_e;
state_e state;

reg stall1;
reg done6;

always_comb
	done6 = done64|rob_done[rse_o.rndx];

always_ff @(posedge clk)
if (rst) begin
	state <= WAIT_FOR_OP;
	done <= TRUE;
	stall1 <= FALSE;
	rse_o <= {$bits(reservation_station_entry_t){1'b0}};
	adrv <= INV;
	agen_v <= INV;
end
else begin
	case(state)
	WAIT_FOR_OP:
		if (rse_i.v) begin
			if (rse_i.mem)
				state <= MEM_START;
			else
				state <= WAIT_FOR_DONE;
			rse_o <= rse_i;
			done <= FALSE;
			stall1 <= TRUE;
		end
	WAIT_FOR_DONE:
		if (done6) begin
			done <= TRUE;
			state <= DONE_WAIT;
		end
		// Prevent lock-up on mem exception.
		else if (rse_o.mem & agen_rse.excv) begin
			done <= TRUE;
			state <= DONE_WAIT;
		end
	// Wait a couple of clock cycles after done asserted for rse to clear.
	DONE_WAIT:	state <= CLEAR_RSE;
	CLEAR_RSE:
		begin
			state <= RSE_CLEARED;
			rse_o <= {$bits(reservation_station_entry_t){1'b0}};
		end
	RSE_CLEARED:
		begin
			state <= WAIT_FOR_OP;//GO_WAIT;
			stall1 <= FALSE;
		end
	GO_WAIT:
		state <= WAIT_FOR_OP;

	// Memory states
	// Address valid needs to go active two clock cycles after the memory
	// operation begins as that is the time required to calculate the 
	// address. It also needs to go low and stay low once the address has
	// been translated.
	// Note that the memory operation may be stomped on causing a premature
	// finish.
	MEM_START:
		begin	
			agen_v <= VAL;
			if (done6) begin	// stomped?
				agen_v <= INV;
				done <= TRUE;
				state <= DONE_WAIT;
			end
			else
				state <= MEM1;
		end
	MEM1:	
		begin
			if (done6) begin	// stomped?
				agen_v <= INV;
				done <= TRUE;
				state <= DONE_WAIT;
			end
			else
				state <= MEM_LDA;
		end
	MEM_LDA:
		begin
			if (done6) begin	// stomped?
				agen_v <= INV;
				done <= TRUE;
				state <= DONE_WAIT;
			end
			else begin
				adrv <= VAL;
				state <= MEM_WAIT_FOR_DONE;
			end
		end
	MEM_WAIT_FOR_DONE:
		begin
			if (tlb_v)
				adrv <= INV;
			if (done6) begin
				agen_v <= INV;
				done <= TRUE;
				state <= DONE_WAIT;
			end
			// Prevent lock-up on mem exception.
			else if (rse_o.mem & agen_rse.excv) begin
				agen_v <= INV;
				done <= TRUE;
				state <= DONE_WAIT;
			end
		end
	default:	state <= WAIT_FOR_OP;
	endcase
end

assign ld_adr = state==MEM_LDA;
assign clr_agen_rse = state==CLEAR_RSE;
assign done_wait = state==DONE_WAIT;
assign stall = (state==WAIT_FOR_OP && rse_i.v) || stall1;
assign tlb_done = (state==MEM_WAIT_FOR_DONE) && tlb_v;

endmodule
