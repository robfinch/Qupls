// ============================================================================
//        __
//   \\__/ o\    (C) 2021-2026  Robert Finch, Waterloo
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
// ============================================================================

import const_pkg::*;
import Qupls5_pkg::*;

module Qupls5_decode_alu(instr, alu);
input Qupls5_pkg::micro_op_t instr;
output alu;

function fnIsAlu;
input Qupls5_pkg::micro_op_t ir;
begin
	fnIsAlu = 1'b0;
	case(ir.opcode)
	Qupls5_pkg::OP_PPC_ADDI:		fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_ADDIC:		fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_ADDICR:	fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_ADDIS:		fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_SUBFIC:	fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_CMPI:		fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_CMPLI:		fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_ANDI:		fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_ANDIS:		fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_ORI:		fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_ORIS:		fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_XORI:		fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_XORIS:		fnIsAlu = 1'b1;
	Qupls5_pkg::OP_PPC_RLWINM,
	Qupls5_pkg::OP_PPC_RLWNM,
	Qupls5_pkg::OP_PPC_RLWIMI,
	Qupls5_pkg::OP_PPC_RLDIC:
		fnIsAlu = 1'b1;
	Qupls5_pkg::OP_19:
		casez(ir.func)
		Qupls5_pkg::FN19_MCRF,
		Qupls5_pkg::FN19_CRAND,
		Qupls5_pkg::FN19_CRNAND,
		Qupls5_pkg::FN19_CRANDC,
		Qupls5_pkg::FN19_CROR,
		Qupls5_pkg::FN19_CRORC,
		Qupls5_pkg::FN19_CRNOR,
		Qupls5_pkg::FN19_CRXOR,
		Qupls5_pkg::FN19_CREQV,
		10'b?????00010:
			fnIsAlu = 1'b1;
		default:
			fnIsAlu = 1'b0;
		endcase
	Qupls5_pkg::OP_31:
		case(ir.func)
		// Indexed loads and stores
		Qupls5_pkg::FN31_LBZX,
		Qupls5_pkg::FN31_LHZX,
		Qupls5_pkg::FN31_LHAX,
		Qupls5_pkg::FN31_LWZX,
		Qupls5_pkg::FN31_LBZUX,
		Qupls5_pkg::FN31_LHZUX,
		Qupls5_pkg::FN31_LHAUX,
		Qupls5_pkg::FN31_LWZUX,
		Qupls5_pkg::FN31_LWAUX,
		Qupls5_pkg::FN31_LWAX,
		Qupls5_pkg::FN31_LDX,
		Qupls5_pkg::FN31_LDUX,
		Qupls5_pkg::FN31_STBX,
		Qupls5_pkg::FN31_STHX,
		Qupls5_pkg::FN31_STWX,
		Qupls5_pkg::FN31_STBUX,
		Qupls5_pkg::FN31_STHUX,
		Qupls5_pkg::FN31_STWUX,
		Qupls5_pkg::FN31_STDX,
		Qupls5_pkg::FN31_STDUX:
			fnIsAlu = 1'b0;
		default:
			fnIsAlu = 1'b1;
		endcase
	default:
		fnIsAlu = 1'b0;
	endcase
end
endfunction

assign alu = instr.v ? fnIsAlu(instr) : TRUE;

endmodule
