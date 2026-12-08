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

import Qupls5_pkg::*;

module Qupls5_decode_store(instr, store, vstore, vstore_ndx);
input Qupls5_pkg::micro_op_t instr;
output store;
output vstore;
output vstore_ndx;

function fnIsStore;
input Qupls5_pkg::micro_op_t op;
begin
	case(op.opcode)
	Qupls5_pkg::OP_PPC_STB,
	Qupls5_pkg::OP_PPC_STH,
	Qupls5_pkg::OP_PPC_STW,
	Qupls5_pkg::OP_PPC_STD,
	Qupls5_pkg::OP_PPC_STBU,
	Qupls5_pkg::OP_PPC_STHU,
	Qupls5_pkg::OP_PPC_STWU:
		fnIsStore = 1'b1;
	Qupls5_pkg::OP_31:
		case(op.func)
		Qupls5_pkg::FN31_STBX,
		Qupls5_pkg::FN31_STHX,
		Qupls5_pkg::FN31_STWX,
		Qupls5_pkg::FN31_STDX,
		Qupls5_pkg::FN31_STBUX,
		Qupls5_pkg::FN31_STHUX,
		Qupls5_pkg::FN31_STWUX,
		Qupls5_pkg::FN31_STDUX:
			fnIsStore = 1'b1;
		default:
			fnIsStore = 1'b0;
		endcase
	default:
		fnIsStore = 1'b0;
	endcase
end
endfunction

function fnIsStoreVec;
input Qupls5_pkg::micro_op_t op;
begin
	case(op.opcode)
	default:
		fnIsStoreVec = 1'b0;
	endcase
end
endfunction

function fnIsStoreVn;
input Qupls5_pkg::micro_op_t op;
begin
	case(op.opcode)
	default:
		fnIsStoreVn = 1'b0;
	endcase
end
endfunction
assign store = fnIsStore(instr);
assign vstore = fnIsStoreVec(instr);
assign vstore_ndx = fnIsStoreVn(instr);

endmodule
