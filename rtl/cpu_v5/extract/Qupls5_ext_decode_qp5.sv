// ============================================================================
//        __
//   \\__/ o\    (C) 2025-2026  Robert Finch, Waterloo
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
// Decoding that takes place at the extract stage must be simple and fast.
// It is using the output of the instruction aligned which is itself a mux.
// The extract stage does not have micro-ops to work with, it must work with
// raw instruction data. Fortunately all the instructions needing decoding
// map 1:1 with micro-ops. Only jumps and branches are decoded as shown
// below. These instructions are needed to feed the fetch stage.
// ============================================================================

import const_pkg::*;
import Qupls5_pkg::*;

module Qupls5_ext_decode_qp5(ip, instr, overhang, bsr, jsr, bra, jmp, bcc, rtd,
  nop, bsr_tgt, jsr_tgt, bcc_tgt, sys, sys_tgt, smij_tgt, bcc_reg, smij);
parameter MWIDTH = Qupls5_pkg::MWIDTH;
input Qupls5_pkg::pc_address_ex_t ip;
input Qupls5_pkg::micro_op_t instr;
input [63:0] overhang;
output reg bsr;
output reg jsr;
output reg bra;
output reg jmp;
output reg bcc;
output reg rtd;
output reg nop;
output reg sys;
output reg bcc_reg;
output reg smij;
output Qupls5_pkg::pc_address_ex_t bsr_tgt;
output Qupls5_pkg::pc_address_ex_t jsr_tgt;
output Qupls5_pkg::pc_address_ex_t bcc_tgt;
output Qupls5_pkg::pc_address_ex_t sys_tgt;
output Qupls5_pkg::pc_address_ex_t smij_tgt;

reg [9:0] smij_index;

always_comb nop = instr[6:0]==Qupls5_pkg::OP_NOP;
always_comb bsr = instr[6:0]==Qupls5_pkg::OP_BSR;
always_comb bra = instr[6:0]==Qupls5_pkg::OP_BRA;
always_comb jsr = instr[6:0]==Qupls5_pkg::OP_JSR;
always_comb jmp = instr[6:0]==Qupls5_pkg::OP_JMP;
always_comb sys = instr[6:0]==Qupls5_pkg::OP_SYS;
always_comb smij = instr[6:0]==Qupls5_pkg::OP_SMIJ;
always_comb bcc_reg = FALSE;

// For conditional branches we have to detect if it is a branch-to-register
// value. If so, the address cannot be predicted at this stage. It will
// need to wait until it resolves.
always_comb
	case(instr.opcode)
	Qupls5_pkg::OP_BCC,
	Qupls5_pkg::OP_BCCU,
	Qupls5_pkg::OP_MBCC,
	Qupls5_pkg::OP_FBCC:
		bcc = instr.ms[2];	// Constant or register value?
	default:
		bcc = FALSE;
	endcase
always_comb rtd = instr.opcode==Qupls5_pkg::OP_CAP && instr.func==Qupls5_pkg::CAP_RET;
// To compute the virtual address the offset is added to the base, so it needs
// to be subtracted off when set.
always_comb begin bsr_tgt = ip; bsr_tgt.cap.offset = ip.cap.offset + instr.imm - ip.cap.base; end
always_comb begin jsr_tgt = ip; jsr_tgt.cap.offset = instr.imm - ip.cap.base; end
always_comb begin
	bcc_tgt = ip; 
	if (instr.x)
		bcc_tgt.cap.offset = ip.cap.offset + {{31{overhang[31]}},overhang[31:0],1'd0} - ip.cap.base;
	else
		bcc_tgt.cap.offset = ip.cap.offset + {{55{instr[28]}},instr[28:22],instr[11],1'b0} - ip.cap.base;
end
always_comb begin sys_tgt = ip; sys_tgt.cap.offset = Qupls5_pkg::SYSCALL_VECT - ip.cap.base; end
// Compute smij index and round up to next tetra.
always_comb begin
	smij_index = instr.imm[5:0] * {4'd1 + instr.imm[7:6]} + 10'd3;
	smij_index[0] = 1'b0;
end
always_comb begin smij_tgt = ip; smij_tgt.cap.offset = ip.cap.offset + smij_index - ip.cap.base; end
	
endmodule
