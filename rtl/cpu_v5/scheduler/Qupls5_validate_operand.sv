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
// Operand value filtering.
// Only when the physical register is correct, is the operand value output along
// with a valid signal.
//
// 1860 LUTs / 0 FFs (0 bypassing inputs)
// 5010 LUTs / 0 FFs (8 bypassing inputs) performance
// ============================================================================

import const_pkg::*;
import cpu_types_pkg::*;
import Qupls5_pkg::*;

module Qupls5_validate_operand(clk, rf_oper_i, oper_i, oper_o, operh_i, operh_o,
	wp_hist_i, bypass_i);
parameter MWIDTH = 4;
parameter NBPI = 8;					// number of bypassing inputs
parameter NENTRY = 3;
parameter NREG_PORTS = 12;
parameter NREG_WPORTS = 13;
parameter pFPCSR = FALSE;
input clk;
input Qupls5_pkg::operand_t [NREG_WPORTS-1:0] wp_hist_i [0:4];
input Qupls5_pkg::operand_t [NREG_PORTS-1:0] rf_oper_i;
input Qupls5_pkg::operand_t [NENTRY-1:0] oper_i;
output Qupls5_pkg::operand_t [NENTRY-1:0] oper_o;
input Qupls5_pkg::operand_t [NENTRY-1:0] operh_i;
output Qupls5_pkg::operand_t [NENTRY-1:0] operh_o;
input Qupls5_pkg::operand_t [NBPI-1:0] bypass_i;

genvar g;

// The same logic is requred for both halves of a double-word operand. So, it is
// made into a module.

generate begin : gOper
begin
	for (g = 0; g < NENTRY; g = g + 1) begin
		// Lower hald of double-word operand
		modOperFilter #(
			.MWIDTH(MWIDTH),
			.NBPI(NBPI),
			.NENTRY(NENTRY),
			.NREG_PORTS(NREG_PORTS),
			.NREG_WPORTS(NREG_WPORTS),
			.pFPCSR(pFPCSR)
		)
		umod1l (
			clk,
			oper_i[g],
			oper_o[g],
			rf_oper_i,
			wp_hist_i,
			bypass_i
		);
		// Upper half of operand
		modOperFilter #(
			.MWIDTH(MWIDTH),
			.NBPI(NBPI),
			.NENTRY(NENTRY),
			.NREG_PORTS(NREG_PORTS),
			.NREG_WPORTS(NREG_WPORTS),
			.pFPCSR(pFPCSR)
		)
		umod1h (
			clk,
			operh_i[g],
			operh_o[g],
			rf_oper_i,
			wp_hist_i,
			bypass_i
		);
	end
end
end
endgenerate

endmodule

module modOperFilter(clk, operi, opero, rf_oper_i, wp_hist_i, bypass_i);
parameter MWIDTH = 4;
parameter NBPI = 8;					// number of bypassing inputs
parameter NENTRY = 3;
parameter NREG_PORTS = 12;
parameter NREG_WPORTS = 13;
parameter pFPCSR = FALSE;
input clk;
input Qupls5_pkg::operand_t operi;
output Qupls5_pkg::operand_t opero;
input Qupls5_pkg::operand_t [NREG_PORTS-1:0] rf_oper_i;
input Qupls5_pkg::operand_t [NREG_WPORTS-1:0] wp_hist_i [0:4];
input Qupls5_pkg::operand_t [NBPI-1:0] bypass_i;

integer jj,kk;

//always_ff @(posedge clk)
always_comb
begin
	opero = operi;
	opero.flags = {$bits(flags_t){1'b0}};
	if (!operi.v) begin
		if (operi.z) begin
			opero.val = value_zero;
			opero.flags = 8'h00;
			opero.v = VAL;
		end
		else if (operi.is_const) begin
			opero.v = VAL;
			opero.val = operi.val;
			opero.flags = 8'h00;
		end
		else
			// Check if operand matches incoming write port history.
			/* This sometimes did not work in SIM. It was only present to improve
			   performance, but is fairly costly.
			if (!opero.v)
				foreach (wp_hist_i[jj]) begin
					for (kk = 0; kk < 4; kk = kk + 1) begin
						if (opero.pRn==wp_hist_i[jj][kk].pRn && wp_hist_i[jj][kk].v) begin
							opero.v = VAL;
							opero.val = wp_hist_i[jj][kk].val;
							break;
						end
					end
				end
			*/
			// Check if operand matches requested register feedback.
			begin
				foreach (rf_oper_i[jj]) begin
					if (opero.pRn==rf_oper_i[jj].pRn && rf_oper_i[jj].v) begin
						opero.v = VAL;
						opero.val = rf_oper_i[jj].val;
						opero.flags = rf_oper_i[jj].flags;	
						break;
					end
					/*
					else if ((pFPCSR & rf_oper_i[jj].fpcsr) && rf_oper_i[jj].v) begin
						opero = rf_oper_i[jj];
						break;
					end
					*/
				end
			// Bypassing from the input to the register file trims a clock cycle off
			// latency.
			// We could also bypass directly from the outputs of the functional units.
			// This is not done here due to the size of the bypass network. There are
			// 14 functional units that could be bypassed.
			// However, there is bypassing from the output of the first SAU.
			if (Qupls5_pkg::PERFORMANCE) begin
				if (!operi.v)
					for (jj = 0; jj < NBPI; jj = jj + 1) begin //check phys reg???
						if (operi.pRn==bypass_i[jj].pRn && bypass_i[jj].v) begin
							opero = bypass_i[jj];
							opero.v = VAL;
							break;
						end
					end
			end
		end
	end
end
endmodule
