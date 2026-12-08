// ============================================================================
//        __
//   \\__/ o\    (C) 2026  Robert Finch, Waterloo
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

module Qupls5_agen_exc(rst, clk, ddc, clr_agen_rse, rse_i, agen_rse, adr,
	excv, exc);
parameter SUPPORT_CAPABILITIES = Qupls5_pkg::SUPPORT_CAPABILITIES;
input rst;
input clk;
input capability_pkg::uc64_capability_t ddc;
input clr_agen_rse;
input Qupls5_pkg::reservation_station_entry_t rse_i;
output Qupls5_pkg::reservation_station_entry_t agen_rse;
input [63:0] adr;
output reg excv;
output Qupls5_pkg::cause_code_t exc;

// Variables
reg [63:0] base;
reg [64:0] top;
reg [23:0] perms;
reg tags_bad;


always_ff @(posedge clk)
	base <= rse_i.Rs1z ? 64'd0 : rse_i.pc.cap.flags[0] || !SUPPORT_CAPABILITIES ? ddc.base : rse_i.cap_arg.val.base;
always_ff @(posedge clk)
	top <= (rse_i.Rs1z ? 65'h10000000000000000 : rse_i.pc.cap.flags[0] || !SUPPORT_CAPABILITIES  ? ddc.top : rse_i.cap_arg.val.top) - 65'd8;
always_ff @(posedge clk)
	perms <= rse_i.Rs1z ? 24'h0 : rse_i.pc.cap.flags[0] || !SUPPORT_CAPABILITIES  ? ddc.perms : rse_i.cap_arg.val.perms;
always_ff @(posedge clk)
	tags_bad <= !rse_i.cap_arg.flags.cap || rse_i.arg[2].flags.cap;


always_ff @(posedge clk)
if (rst) begin
	excv <= INV;
	exc <= Qupls5_pkg::FLT_NONE;
	agen_rse <= {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};
end
else begin
	if (clr_agen_rse)
		agen_rse <= {$bits(reservation_station_entry_t){1'b0}};
	else if (rse_i.vlsndx|rse_i.vls|rse_i.amo|rse_i.load|rse_i.store) begin
		agen_rse <= rse_i;
		excv <= INV;
		exc <= Qupls5_pkg::FLT_NONE;
		// If Rs1 is not a capability, or if Rs2 is)
		if (SUPPORT_CAPABILITIES) begin
			if (tags_bad) begin
				excv <= VAL;
				exc <= Qupls5_pkg::FLT_CTAG;
				agen_rse.excv <= VAL;
				agen_rse.exc <= Qupls5_pkg::FLT_CTAG;
			end
			else if (adr < base || adr >= top) begin
				excv <= VAL;
				exc <= Qupls5_pkg::FLT_CBOUNDS;
				agen_rse.excv <= VAL;
				agen_rse.exc <= Qupls5_pkg::FLT_CBOUNDS;
			end
			else if ((rse_i.load && !perms[2]) || (rse_i.store && !perms[3])) begin	// permit load(2) or store(3)
				excv <= VAL;
				exc <= Qupls5_pkg::FLT_CPERMS;
				agen_rse.excv <= VAL;
				agen_rse.exc <= Qupls5_pkg::FLT_CPERMS;
			end
		end
	end
end

endmodule
