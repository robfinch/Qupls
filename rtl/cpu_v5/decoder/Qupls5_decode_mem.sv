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
// ============================================================================

import Qupls5_pkg::*;

module Qupls5_decode_mem(instr, mem);
input Qupls5_pkg::micro_op_t instr;
output mem;

function fnIsMem;
input Qupls5_pkg::micro_op_t op;
begin
	case(op.opcode)
	Qupls5_pkg::OP_PPC_LBZ,
	Qupls5_pkg::OP_PPC_LHZ,
	Qupls5_pkg::OP_PPC_LHA,
	Qupls5_pkg::OP_PPC_LWZ,
	Qupls5_pkg::OP_PPC_LWA,
	Qupls5_pkg::OP_PPC_LQ,
	Qupls5_pkg::OP_PPC_STB,
	Qupls5_pkg::OP_PPC_STH,
	Qupls5_pkg::OP_PPC_STW,
	Qupls5_pkg::OP_PPC_STD,
	Qupls5_pkg::OP_PPC_LBZU,
	Qupls5_pkg::OP_PPC_LHZU,
	Qupls5_pkg::OP_PPC_LHAU,
	Qupls5_pkg::OP_PPC_LWZU,
	Qupls5_pkg::OP_PPC_STBU,
	Qupls5_pkg::OP_PPC_STHU,
	Qupls5_pkg::OP_PPC_STWU:
		fnIsMem = 1'b1;
	Qupls5_pkg::OP_31:
		case(op.func)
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
			fnIsMem = 1'b1;
		default:
			fnIsMem = 1'b0;
		endcase
	default:
			fnIsMem = 1'b0;
	endcase
end
endfunction

assign mem = fnIsMem(instr);

endmodule
