// ============================================================================
//        __
//   \\__/ o\    (C) 2023-2026  Robert Finch, Waterloo
//    \  __ /    All rights reserved.
//     \/_//     robfinch<remove>@finitron.ca
//       ||
//
//	decode_const.sv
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
// 890 LUTs
// ============================================================================

import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;
import fp16Pkg::*;
import fp32Pkg::*;
import fp64Pkg::*;

module Qupls5_decode_const_qp5(ip, ins, imma, immb, immc, immd,
	has_imma, has_immb, has_immc, has_immd);
parameter SUPPORT_POSTFIX = Qupls5_pkg::SUPPORT_POSTFIX;
input cpu_types_pkg::pc_address_t ip;
input Qupls5_pkg::micro_op_t ins;
output reg [63:0] imma;
output reg [63:0] immb;
output reg [63:0] immc;
output reg [63:0] immd;
output reg has_imma;
output reg has_immb;
output reg has_immc;
output reg has_immd;

integer n;
Qupls5_pkg::micro_op_t insf;
wire [63:0] imm16x64a;
wire [63:0] imm16x64b;
wire [63:0] imm16x64c;
wire [63:0] imm32x64a;
wire [63:0] imm32x64b;
wire [63:0] imm32x64c;
reg [2:0] ndx;
reg flt;
reg [1:0] fltpr;
reg [31:0] finsA, finsB, finsC;
reg [63:0] cnsta,cnstb,cnstc,cnstd,cnst;
reg has_cnsta;
reg has_cnstb;
reg has_cnstc;
reg has_cnstd;
reg cnsta85;
reg cnstb85;
reg cnstc85;
reg cnstd85;

/*
fpCvt16To64 ucvt16x64a(cnst1[15:0], imm16x64a);
fpCvt16To64 ucvt16x64b(cnst2[15:0], imm16x64b);
fpCvt16To64 ucvt16x64C(cnst3[15:0], imm16x64c);
fpCvt32To64 ucvt32x64a(cnst1[31:0], imm32x64a);
fpCvt32To64 ucvt32x64b(cnst2[31:0], imm32x64b);
fpCvt32To64 ucvt32x64C(cnst3[31:0], imm32x64c);
*/
FP64 c64Rs1,c64Rs2,c64Rs3;
FP32 c32Rs1,c32Rs2,c32Rs3;
// Design cannot route with constant ROMs
//fpConstROM64 ucr1 (.a(ins.Rs1), .o(c64Rs1));
//fpConstROM64 ucr2 (.a(ins.Rs2), .o(c64Rs2));
//fpConstROM64 ucr3 (.a(ins.Rs3), .o(c64Rs3));
//fpConstROM32 ucr4 (.a(ins.Rs1), .o(c32Rs1));
//fpConstROM32 ucr5 (.a(ins.Rs2), .o(c32Rs2));
//fpConstROM32 ucr6 (.a(ins.Rs3), .o(c32Rs3));

reg [1:0] q;
reg [1:0] wh;
reg [7:0] vpfx;					// valid postfix indicator

always_comb
begin
	flt = 1'd0;
	imma = 64'd0;
	immb = 64'd0;
	immc = 64'd0;
	immd = 64'd0;
	cnsta = 64'd0;
	cnstb = 64'd0;
	cnstc = 64'd0;
	cnstd = 64'd0;
	cnsta85 = FALSE;
	cnstb85 = FALSE;
	cnstc85 = FALSE;
	cnstd85 = FALSE;
	has_imma = 1'b0;
	has_immb = 1'b0;
	has_immc = 1'b0;
	has_immd = 1'b0;
	has_cnsta = 1'b0;
	has_cnstb = 1'b0;
	has_cnstc = 1'b0;
	has_cnstd = 1'b0;
	finsA = 1'd0;
	finsB = 1'd0;
	finsC = 1'd0;

	case(ins.opcode)
	Qupls5_pkg::OP_R3B,Qupls5_pkg::OP_R3W,Qupls5_pkg::OP_R3T,Qupls5_pkg::OP_R3O,
	Qupls5_pkg::OP_VR3B,Qupls5_pkg::OP_VR3W,Qupls5_pkg::OP_VR3T,Qupls5_pkg::OP_VR3O,
	Qupls5_pkg::OP_VSR3B,Qupls5_pkg::OP_VSR3W,Qupls5_pkg::OP_VSR3T,Qupls5_pkg::OP_VSR3O,
	Qupls5_pkg::OP_CHK:
		begin
			if (ins.ms[0]) begin
				if (ins.x)
					imma = ins.imm;
				else
					imma = {{59{ins.Rs1[4]}},ins.Rs1[4:0]};
				has_imma = TRUE;
			end
			if (ins.ms[1]) begin
				if (ins.x)
					immb = ins.imm;
				else
					immb = {{59{ins.Rs2[4]}},ins.Rs2[4:0]};
				has_immb = TRUE;
			end
			if (ins.ms[2]) begin
				immc = {{59{ins.Rs3[4]}},ins.Rs3[4:0]};
				has_immc = TRUE;
			end
		end

	Qupls5_pkg::OP_FLTH:
		begin
			case(ins.Rs1[4:0])
			/*
			7'd0:
				begin
					imma = 64'd0;									// +0.0
					has_imma = TRUE;
				end
			7'd1:
				begin
					imma = 64'h7fffffffffff3c00;	// +1.0 Nan boxed
					has_imma = TRUE;
				end
			*/
			default:
				;
			endcase
			/*
			else if (ins.ms[0]) begin
				if (ins.Rs1==7'd0)
					imma = 64'd0;
				else
					imma = {ins.Rs1[5],47'h7FFFFFFFFFFF,ins.Rs1[5],5'h0C+ins.Rs1[5:3],ins.Rs1[2:0],7'b0};
				has_imma = TRUE;
			end
			*/
			case(ins.Rs2[4:0])
			/*
			7'd0:
				begin
					immb = 64'd0;									// +0.0
					has_immb = TRUE;
				end
			7'd1:
				begin
					immb = 64'h7fffffffffff3c00;	// +1.0 Nan boxed
					has_immb = TRUE;
				end
			*/
			default:
				;
			endcase
			/*
			else if (ins.ms[1]) begin
				if (ins.Rs2==7'd0)
					immb = 64'd0;
				else
					immb = {ins.Rs2[5],47'h7FFFFFFFFFFF,ins.Rs2[5],5'h0C+ins.Rs2[5:3],ins.Rs2[2:0],7'b0};
				has_immb = TRUE;
			end
			*/
			case(ins.Rs3[4:0])
			/*
			7'd0:
				begin
					immc = 64'd0;									// +0.0
					has_immc = TRUE;
				end
			7'd1:
				begin
					immc = 64'h7fffffffffff3c00;	// +1.0 Nan boxed
					has_immc = TRUE;
				end
			*/
			default:
				;
			endcase
			/*
			else if (ins.ms[2]) begin
				if (ins.Rs3==7'd0)
					immc = 64'd0;
				else
					immc = {ins.Rs3[5],47'h7FFFFFFFFFFF,ins.Rs3[5],5'h0C+ins.Rs3[5:3],ins.Rs3[2:0],7'b0};
				has_immc = TRUE;
			end
			*/
		end

	Qupls5_pkg::OP_FLTS:
		begin
			case(ins.Rs1[4:0])
			/*
			7'd0:
				begin
					imma = 64'd0;									// +0.0
					has_imma = TRUE;
				end
			7'd1:
				begin
					imma = 64'h7fffffff3f800000;	// +1.0 Nan boxed
					has_imma = TRUE;
				end
			*/
			default:
				;
			endcase
			/*
			else if (ins.ms[0]) begin
				imma = c32Rs1;
				has_imma = TRUE;
			end
			*/
			case(ins.Rs2[4:0])
			default:
				;
			endcase
			/*
			else if (ins.ms[1]) begin
				immb = c32Rs2;
				has_immb = TRUE;
			end
			*/
			case(ins.Rs3[4:0])
			default:
				;
			endcase
			/*
			else if (ins.ms[2]) begin
				immc = c32Rs3;
				has_immc = TRUE;
			end
			*/
		end

	Qupls5_pkg::OP_FLTD:
		begin
			case(ins.Rs1[4:0])
			default:
				;
			endcase
			/*
			else if (has_cnsta) begin
				imma = {cnsta,ins.Rs1[5:0],18'd0};
				has_imma = TRUE;
			end
			*/
			/*
			else if (ins.ms[0]) begin
				imma = c64Rs1;
				has_imma = TRUE;
			end
			*/
			case(ins.Rs2[4:0])
			default:
				;
			endcase
			/*
			else if (has_cnstb) begin
				immb = {cnstb,ins.Rs2[5:0],18'd0};
				has_immb = TRUE;
			end
			else if (ins.ms[1]) begin
				immb = c64Rs2;
				has_immb = TRUE;
			end
			*/
			case(ins.Rs3[4:0])
			default:
				;
			endcase
			/*
			else if (has_cnstc) begin
				immc = {cnstc,ins.Rs3[5:0],18'd0};
				has_immc = TRUE;
			end
			else if (ins.ms[2]) begin
				immc = c64Rs3;
				has_immc = TRUE;
			end
			*/
		end
	// ToDo: encoding for parallel and quad precision.
/*
	Qupls5_pkg::OP_FLTQ,
	Qupls5_pkg::OP_VFLTH,Qupls5_pkg::OP_VFLTS,Qupls5_pkg::OP_VFLTD,
	Qupls5_pkg::OP_VSFLTH,Qupls5_pkg::OP_VSFLTS,Qupls5_pkg::OP_VSFLTD:
		begin
			if (has_cnsta) begin
				imma = {cnsta,ins.Rs1[5:0]};
				has_imma = TRUE;
			end
			if (has_cnstb) begin
				immb = {cnstb,ins.Rs2[5:0]};
				has_immb = TRUE;
			end
			if (has_cnstc) begin
				immc = {cnstc,ins.Rs3[5:0]};
				has_immc = TRUE;
			end
		end
*/
	// Quick immediate mode		Rd=Rs1+imm
	Qupls5_pkg::OP_ADDI,Qupls5_pkg::OP_MULI,Qupls5_pkg::OP_DIVI,
	Qupls5_pkg::OP_SUBFI,Qupls5_pkg::OP_CMPI,
	Qupls5_pkg::OP_MULUI,Qupls5_pkg::OP_DIVUI,Qupls5_pkg::OP_CMPUI,
	Qupls5_pkg::OP_ORI,Qupls5_pkg::OP_XORI,
	Qupls5_pkg::OP_ANDI:
		begin
			has_immb = TRUE;
			immb = ins.imm;
		end

	Qupls5_pkg::OP_LOADI:
		begin
			immb = ins.imm;
			has_immb = TRUE;
			imma = value_zero;
			has_imma = TRUE;
		end

	Qupls5_pkg::OP_CSR:
		begin
		end

	Qupls5_pkg::OP_LOADA,
	Qupls5_pkg::OP_LOAD0,Qupls5_pkg::OP_LOADZ0,
	Qupls5_pkg::OP_LOAD1,Qupls5_pkg::OP_LOADZ1,
	Qupls5_pkg::OP_LOAD2,Qupls5_pkg::OP_LOADZ2,
	Qupls5_pkg::OP_LOAD3,Qupls5_pkg::OP_LOADZ3,
	Qupls5_pkg::OP_CLOAD:
		begin
			/*
			else if (ins.Rs1==Qupls5_pkg::IP_REG) begin
				imma = ip;
				has_imma = TRUE;
			end
			*/
			has_immc = TRUE;
			immc = ins.imm;
		end
	Qupls5_pkg::OP_LOADN,Qupls5_pkg::OP_LOADZN,
	Qupls5_pkg::OP_STOREN:
		begin
		end

	Qupls5_pkg::OP_STORE0,
	Qupls5_pkg::OP_STORE1,
	Qupls5_pkg::OP_STORE2,
	Qupls5_pkg::OP_STORE3,
	Qupls5_pkg::OP_CSTORE:
		begin
			/*
			else if (ins.Rs1==Qupls5_pkg::IP_REG) begin
				imma = ip;
				has_imma = TRUE;
			end
			*/
			has_immc = TRUE;
			immc = ins.imm;
		end
/*
	Qupls5_pkg::OP_STI:
		begin
			if (ins.Rs1==8'd0) begin
				imma = value_zero;
				has_imma = TRUE;
			end
			else if (ins.Rs1==8'd127) begin
				imma = ip;
				has_imma = TRUE;
			end
			if (ins.Rs2==8'd0) begin
				immb = value_zero;
				has_immb = TRUE;
			end
			has_immc = TRUE;
			if (SUPPORT_POSTFIX & has_cnstc)
				immc = {cnstc,ins.imm[14:0]};
			else
				immc = {{49{ins.imm[14]}},ins.imm[14:0]};
			has_immd = TRUE;
			immd = {{59{ins.Rd[4]}},ins.Rd[4:0]};
		end
*/
	Qupls5_pkg::OP_BCC,
	Qupls5_pkg::OP_BCCU:
		begin
			if (ins.ms[0]) begin
				imma = {{59{ins.Rs1[4]}},ins.Rs1[4:0]};
				has_imma = TRUE;
			end
			if (ins.ms[1]) begin
				immb = {{59{ins.Rs2[4]}},ins.Rs2[4:0]};
				has_immb = TRUE;
			end
			// Immediate is already shifted left twice
			if (ins.ms[2]) begin
				immc = ins.imm;
				has_immc = TRUE;
			end
		end

	Qupls5_pkg::OP_FBCC:
		begin
			/*
			else if (has_cnsta) begin
				imma = {cnsta,ins.Rs1[5:0],18'd0};
				has_imma = TRUE;
			end
			*/
			/*
			else if (ins.ms[0]) begin
				imma = c64Rs1;
				has_imma = TRUE;
			end
			*/
			/*
			else if (has_cnstb) begin
				immb = {cnstb,ins.Rs2[5:0],18'd0};
				has_immb = TRUE;
			end
			*/
			/*
			else if (ins.ms[1]) begin
				immb = c64Rs2;
				has_immb = TRUE;
			end
			*/
			if (ins.ms[2]) begin
				immc = ins.imm;
				has_immc = TRUE;
			end
		end

	Qupls5_pkg::OP_BRA,Qupls5_pkg::OP_JMP,
	Qupls5_pkg::OP_BSR,Qupls5_pkg::OP_JSR:
		begin
			has_imma = TRUE;
			imma = ins.imm;
		end
	Qupls5_pkg::OP_RET:
		begin
			has_immb = ins.ms[0];
			immb = ins.imm;
		end

	Qupls5_pkg::OP_CAP:
	   case(ins.func)
	   Qupls5_pkg::CAP_RET:
		begin
			/*
			has_immb = TRUE;
			if (SUPPORT_POSTFIX & has_cnstb)
				immb = {cnstb,ins.imm[24:0]};
			else
				immb = {{39{ins.imm[24]}},ins.imm[24:0]};
			*/
		end
		default:  ;
		endcase

	Qupls5_pkg::OP_FENCE:
		begin
			immb = {112'h0,ins[23:8]};
			has_immb = 1'b1;
		end
	default:
		immb = 64'd0;
	endcase

end

endmodule
