// ============================================================================
//        __
//   \\__/ o\    (C) 2024-2026  Robert Finch, Waterloo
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
// LUTs / FFs
// ============================================================================

import const_pkg::*;
import Qupls5_pkg::*;

module Qupls5_commit_count(rst, clk, rob,
	head0, head1, head2, head3, head4, head5,
	tails, cmtcnt, do_commit, htcolls);
parameter COMMIT_WIDTH = 4;
input rst;
input clk;
input Qupls5_pkg::rob_entry_t [Qupls5_pkg::ROB_ENTRIES-1:0] rob;
input rob_ndx_t head0;
input rob_ndx_t head1;
input rob_ndx_t head2;
input rob_ndx_t head3;
input rob_ndx_t head4;
input rob_ndx_t head5;
input rob_ndx_t [11:0] tails;
output reg [2:0] cmtcnt;
output reg do_commit;
output reg htcolls;

integer n1;
reg cmt0,cmt1,cmt2,cmt3,cmt4,cmt5;
wire nan0 = rob[head0].v && rob[head0].nan && !rob[head0].stomped;
wire nan1 = rob[head1].v && rob[head1].nan && !rob[head1].stomped;
wire nan2 = rob[head2].v && rob[head2].nan && !rob[head2].stomped;
wire nan3 = rob[head3].v && rob[head3].nan && !rob[head3].stomped;

always_comb cmt0 = (rob[head0].stomped  || !rob[head0].v || &rob[head0].done) && rob[head0].cmt==2'b00;
always_comb cmt1 = COMMIT_WIDTH > 1 && (rob[head1].stomped  || !rob[head1].v || (&rob[head1].done &&
										!rob[head0].op.decbus.oddball && !rob[head0].excv)) &&
										 rob[head0].cmt==2'b00 && rob[head1].cmt==2'b00 &&
										 (rob[head0].op.pRd != rob[head1].op.pRd || !rob[head0].op.decbus.Rdv || !rob[head1].op.decbus.Rdv)
										;
always_comb cmt2 = COMMIT_WIDTH > 2 && (rob[head2].stomped  || !rob[head2].v || (&rob[head2].done &&
										!rob[head0].op.decbus.oddball && !rob[head1].op.decbus.oddball &&
										!rob[head0].excv && !rob[head1].excv &&
										!(nan0 && nan1))) &&
										 rob[head0].cmt==2'b00 && rob[head1].cmt==2'b00 && rob[head2].cmt==2'b00 &&
										 (rob[head0].op.pRd != rob[head1].op.pRd || !rob[head0].op.decbus.Rdv || !rob[head1].op.decbus.Rdv) &&
										 (rob[head0].op.pRd != rob[head2].op.pRd || !rob[head0].op.decbus.Rdv || !rob[head2].op.decbus.Rdv) &&
										 (rob[head1].op.pRd != rob[head2].op.pRd || !rob[head1].op.decbus.Rdv || !rob[head2].op.decbus.Rdv)
										;
always_comb cmt3 = COMMIT_WIDTH > 3 && (rob[head3].stomped  || !rob[head3].v || (&rob[head3].done &&
										!rob[head0].op.decbus.oddball && !rob[head1].op.decbus.oddball && !rob[head2].op.decbus.oddball &&
										!rob[head0].excv && !rob[head1].excv && !rob[head2].excv &&
										!((nan0 && nan1) || (nan0 && nan2) || (nan1 && nan2)))) &&
										 rob[head0].cmt==2'b00 && rob[head1].cmt==2'b00 && rob[head2].cmt==2'b00 && rob[head3].cmt==2'b00 &&
										 ((rob[head0].op.pRd != rob[head1].op.pRd || !rob[head0].op.decbus.Rdv || !rob[head1].op.decbus.Rdv) && 
										 	(rob[head0].op.pRd != rob[head2].op.pRd || !rob[head0].op.decbus.Rdv || !rob[head2].op.decbus.Rdv) &&
										 	(rob[head0].op.pRd != rob[head3].op.pRd || !rob[head0].op.decbus.Rdv || !rob[head3].op.decbus.Rdv) && 
										  (rob[head1].op.pRd != rob[head2].op.pRd || !rob[head1].op.decbus.Rdv || !rob[head2].op.decbus.Rdv) &&
										  (rob[head1].op.pRd != rob[head3].op.pRd || !rob[head1].op.decbus.Rdv || !rob[head3].op.decbus.Rdv) &&
										  (rob[head2].op.pRd != rob[head3].op.pRd || !rob[head2].op.decbus.Rdv || !rob[head3].op.decbus.Rdv))
										;
always_comb	cmt4 = FALSE;//COMMIT_WIDTH > 3 && (rob[head4].stomped || !rob[head4].v);//!rob[head4].v && (head0 != tails[0] && head0 != tails[1] && head0 != tails[2] && head0 != tails[3] && head0 != tails[4]);
always_comb	cmt5 = FALSE;//COMMIT_WIDTH > 3 && (rob[head5].stomped || !rob[head5].v);//!rob[head5].v && (head0 != tails[0] && head0 != tails[1] && head0 != tails[2] && head0 != tails[3] && head0 != tails[4] && head0 != tails[5]);

// Figure out how many instructions can be committed.
// If there is an oddball instruction (eg. CSR, RTE) then only commit up until
// the oddball. Also, if there is an exception, commit only up until the 
// exception. Otherwise commit instructions that are not valid or are valid
// and done. Do not commit invalid instructions at the tail of the queue.

function fnColls;
input rob_ndx_t head;
input rob_ndx_t tail;
begin
	if (head > tail)
		fnColls = head - tail > (Qupls5_pkg::ROB_ENTRIES-5);	// ToDo: change 5 to 7 if committing six
	else
		fnColls = Qupls5_pkg::ROB_ENTRIES + head - tail > (Qupls5_pkg::ROB_ENTRIES-5);
end
endfunction

always_comb htcolls = fnColls(head0, tails[0]);

// Commit only by instructions with the same checkpoint index. The RAT can
// currently handle only one checkpoint index spec for update.

always_comb//ff @(posedge clk)
if (rst) begin
	cmtcnt = 3'd0;
	do_commit = FALSE;
end
else begin
	cmtcnt = 3'd0;
	if (TRUE || !htcolls) begin
		casez({cmt0,
			cmt1 && ((rob[head1].op.uop.stream.stream==rob[head0].op.uop.stream.stream)|rob[head1].stomped),
			cmt2 && ((rob[head2].op.uop.stream.stream==rob[head0].op.uop.stream.stream)|rob[head2].stomped),
			cmt3 && ((rob[head3].op.uop.stream.stream==rob[head0].op.uop.stream.stream)|rob[head3].stomped),
			cmt4 && ((rob[head4].op.uop.stream.stream==rob[head0].op.uop.stream.stream)|rob[head4].stomped),
			cmt5 && ((rob[head5].op.uop.stream.stream==rob[head0].op.uop.stream.stream)|rob[head5].stomped)})
		6'b111111:	cmtcnt = 3'd6;
		6'b111110:	cmtcnt = 3'd5;
		6'b11110?:	cmtcnt = 3'd4;
		6'b1110??:	cmtcnt = 3'd3;
		6'b110???:	cmtcnt = 3'd2;
		6'b10????:	cmtcnt = 3'd1;
		default:	cmtcnt = 3'd0;
		endcase
		do_commit = cmt0;
	end
	else
		do_commit = FALSE;
end

endmodule
