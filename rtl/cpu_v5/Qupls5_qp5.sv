// ============================================================================
//        __
//   \\__/ o\    (C) 2023-2026  Robert Finch, Waterloo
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
// 170000 LUTs / 116000 FFs / 175 BRAMs (3 pipes)
// 201000 LUTs / 122500 FFs / 107 BRAMs 86MHz
// 95400 LUTs / 41300 FFs / 119 BRAMs (2 ALU, 1 FPU, 16 checkpoints 32 ROB)
// 91k LUTs / 43.5k FFs / 90 BRAMs (14 vec registers - 1 ALU, 8 checkpoints)
// 103k LUTs / 44.5k FFs / 92 BRAMs / 64 DSPs (14 vec regs - 2 ALU, 8 checkpts)
// 117k LUTs / k FFs / 97 BRAMs / 64 DSPs (24 vec regs - 2 ALU, 8 checkpts)
// 107k LUTs / 41.5k FFs / 132 BRAMS / 72 DSP (14 vec regs - 1 ALU, 8 chkpts)
// 108k LUTs / 49k FFs / 90 BRAMS (2 ALU, 1 FPU, 16 checkpoints 32 ROB)
// ============================================================================

import const_pkg::*;
import wishbone_pkg::*;
import cpu_types_pkg::*;
import cache_pkg::*;
import mmu_pkg::*;
import capability_pkg::*;
import Qupls5_pkg::*;

`undef ZERO
`define ZERO		64'd0

//
// define PANIC types
//
`define PANIC_NONE		4'd0
`define PANIC_FETCHBUFBEQ	4'd1
`define PANIC_INVALIDISLOT	4'd2
`define PANIC_MEMORYRACE	4'd3
`define PANIC_IDENTICALDRAMS	4'd4
`define PANIC_OVERRUN		4'd5
`define PANIC_HALTINSTRUCTION	4'd6
`define PANIC_INVALIDMEMOP	4'd7
`define PANIC_INVALIDFBSTATE 4'd8
`define PANIC_INVALIDIQSTATE 4'd9 
`define PANIC_BRANCHBACK 4'd10
`define PANIC_BADTARGETID	4'd12
`define PANIC_COMMIT 4'd13

module Qupls5_qp5(coreno_i, rst_i, clk_i, ipl, irq, irq_ack,
	irq_i, ivect_i, swstk_i, om_i,
	wb_req, wb_resp, snoop_adr, snoop_v, snoop_tid);
parameter CORENO = 6'd1;
parameter CHANNEL = 6'd1;
parameter SIM = Qupls5_pkg::SIM;
parameter MWIDTH = Qupls5_pkg::MWIDTH;
parameter COMMIT_WIDTH = Qupls5_pkg::COMMIT_WIDTH;
parameter ROB_ENTRIES = Qupls5_pkg::ROB_ENTRIES;
parameter ISTACK_DEPTH = 16;
parameter DISPATCH_STRATEGY = Qupls5_pkg::DISPATCH_STRATEGY;
parameter DISPATCH_WIDTH = 6;
parameter RL_STRATEGY = Qupls5_pkg::RL_STRATEGY;
localparam NREG_RPORTS = Qupls5_pkg::NREG_RPORTS;
parameter NREG_WPORTS = Qupls5_pkg::NREG_WPORTS;
parameter NDATA_PORTS = Qupls5_pkg::NDATA_PORTS;
parameter NRENAME = Qupls5_pkg::MWIDTH * 6;
parameter NFRQ = Qupls5_pkg::NFRQ;
localparam RS_NREG_RPORTS = Qupls5_pkg::NREG_RPORTS;
parameter NRSE = Qupls5_pkg::NRSE;
parameter MICROOPS_PER_INSTR = Qupls5_pkg::MICROOPS_PER_INSTR;
parameter MAX_MICROOPS = 8;
parameter XSTREAMS = Qupls5_pkg::XSTREAMS;
parameter THREADS = Qupls5_pkg::THREADS;
parameter SUPPORT_CAPABILITIES = Qupls5_pkg::SUPPORT_CAPABILITIES;
parameter SUPPORT_CSR0 = Qupls5_pkg::SUPPORT_CSR0;
parameter SUPPORT_CSR1 = Qupls5_pkg::SUPPORT_CSR1;
parameter SUPPORT_REXT = Qupls5_pkg::SUPPORT_REXT;
parameter SUPPORT_PRED = Qupls5_pkg::SUPPORT_PRED;
parameter SUPPORT_XPIPE0 = Qupls5_pkg::SUPPORT_XPIPE0;
parameter SUPPORT_XPIPE1 = Qupls5_pkg::SUPPORT_XPIPE1;
parameter SUPPORT_XPIPE2 = Qupls5_pkg::SUPPORT_XPIPE2;
parameter SUPPORT_XPIPE3 = Qupls5_pkg::SUPPORT_XPIPE3;
parameter SUPPORT_XPIPE4 = Qupls5_pkg::SUPPORT_XPIPE4;
parameter SUPPORT_XPIPE5 = Qupls5_pkg::SUPPORT_XPIPE5;
parameter SUPPORT_XPIPE6 = Qupls5_pkg::SUPPORT_XPIPE6;
parameter SUPPORT_XPIPE = {Qupls5_pkg::SUPPORT_XPIPE5,Qupls5_pkg::SUPPORT_XPIPE4,Qupls5_pkg::SUPPORT_XPIPE3,
	Qupls5_pkg::SUPPORT_XPIPE2,Qupls5_pkg::SUPPORT_XPIPE1,Qupls5_pkg::SUPPORT_XPIPE0};
parameter PERFORMANCE = Qupls5_pkg::PERFORMANCE;
input [63:0] coreno_i;
input rst_i;
input clk_i;
output reg [5:0] ipl;
input irq;
output reg irq_ack;
input [5:0] irq_i;
input [96:0] ivect_i;
input [2:0] swstk_i;
input [2:0] om_i;
output wb_cmd_request256_t wb_req;
input wb_cmd_response256_t wb_resp;
input cpu_types_pkg::address_t snoop_adr;
input snoop_v;
input wb_tranid_t snoop_tid;

// Register read list structure.
// Records the rob entry and operand that needed a read. This is for the benefit
// of easily marking the arguments valid.
typedef struct packed {
	rob_ndx_t rndx;
	logic [2:0] ondx;
	pregno_t regno;
} rrl_t;
rrl_t [NREG_RPORTS-1:0] rrl,rrl_r;

Qupls5_pkg::irq_info_packet_t irq_in = {irq_i,om_i,swstk_i,ivect_i};

wire [5:0] snoop_cid = snoop_tid.channel;
wire ren_rst_busy;
wire rst;
assign rst = rst_i;//|ren_rst_busy;
wb_cmd_request256_t ftatm_req;
wb_cmd_response256_t ftatm_resp;
wb_cmd_request256_t ftaim_req;
wb_cmd_response256_t ftaim_resp;
wb_cmd_request256_t [1:0] ftadm_req;
wb_cmd_response256_t [1:0] ftadm_resp;
wb_cmd_response256_t fta_resp1;
wb_cmd_response256_t ptable_resp;
wb_cmd_request256_t [1:0] cap_tag_req;
wb_cmd_response256_t [1:0] cap_tag_resp;
wire [1:0] cap_tag_hit;

real IPC,PIPC;
integer nn,mm,n2,n3,n4,m4,n5,n6,n8,n9,n10,n11,n12,n13,n14,n15,n17;
integer n16r, n16c, n12r, n12c, n14r, n14c, n17r, n17c, n18r, n18c;
integer n19,n20,n21,n22,n23,n24,n25,n26,n27,n28,n29,i,n30,n31,n32,n33;
integer n34,n35,n36,n37,n38,n39,n40,n41,n42,n43,n44,n45,n46,n47,n48;
integer n49,n50,n51,n52,n53,n54,n55,n56,n57,n58,n59,n60,n61,n62,n63;
integer n64,n65,n66,n67,n68,n69;
integer jj,kk;

genvar g,h,gvg;
reg [127:0] message;
reg [9*8-1:0] stompstr, no_stompstr;

// Clocks
wire clk;
wire clk2x;
assign clk = clk_i;				// convenience
assign clk2x = clk_i;

aregno_t regFPCSR = 7'd125;
aregno_t regSSP = 7'd126;
aregno_t regIP = 7'd127;
reg [9:0] rstcnt;
reg [3:0] panic;
reg int_commit;		// IRQ committed
reg next_step;		// do next step for single stepping
reg ssm_flag;
// hirq squashes the pc increment if there's an irq.
// Normally atom_count is zero.
reg hirq;
Qupls5_pkg::pc_address_ex_t ret_pc;
Qupls5_pkg::pc_address_ex_t misspc;
reg restore_en = 1'b1;
Qupls5_pkg::pc_address_ex_t pc, prev_pc;

wire [15:0] q_rst;
wire [15:0] q_trigger;
wire [15:0] q_rd;
wire [15:0] q_wr;
wire [15:0] q_addr;
wire [63:0] q_rd_data [15:0];
wire [63:0] q_wr_data;

Qupls5_pkg::ex_instruction_t missir;

wire [39:0] TotInsn;		// Committed instructions
wire [39:0] TotValidInsn;	// Valid committed instructions

wire [Qupls5_pkg::PREGS-1:0] unavail_list;			// list of registers made unavailable via copy-targets

wire inject_cl = 1'b0;

rob_ndx_t agen0_rndx, agen1_rndx;
reg [7:0] scan;
rob_ndx_t nonNop;		// ROB index of the next non-NOP instruction.

// prn looks up the register value and causes the value from the register file
// to be output within the same clock cycle.
// prn comes from the renamer. (prn = physical register number)
// rf_reg is an alias.
pregno_t [NREG_RPORTS-1:0] prn;		// ports from the rename stage / reservation station request
pregno_t [NREG_RPORTS+2:0] prn2;	// ports from the rename stage / reservation station request
pregno_t [NRENAME-1:0] prn_ren;		// physical register numbers output from rename
pregno_t [16-NREG_RPORTS-1:0] dummy_prn;

pregno_t [32-1:0] pRs = {10*32{1'b0}};
reg [32-1:0] pRsv = {32{1'b0}};
pregno_t [3:0] bRs [0:7];// = {8*52{1'b0}};
wire [3:0] bRsv [0:7];

pregno_t [63:0] cap_pRs = {10*128{1'b0}};
reg [63:0] cap_pRsv;
pregno_t [3:0] cap_bRs [0:0];// = {8*52{1'b0}};
wire [3:0] cap_bRsv [0:0];

pregno_t [3:0] bRs1 [0:3];
pregno_t [3:0] bRs2 [0:3];
reg [3:0] bRsv1 [0:3];
reg [3:0] bRsv2 [0:3];
rob_ndx_t bFPCSRndx;
wire [15:0] bFPCSRv;

value_t store_argC;
value_t load_res;
value_t ma0,ma1;				// memory address
wire store_argC_v;

cpu_types_pkg::flags_t agen0_argC_flags;

pregno_t agen1_argA_reg;
pregno_t agen1_argB_reg;
pregno_t agen1_argC_reg;
pregno_t agen1_argM_reg;

reg store_aRegv;

Qupls5_pkg::lsq_ndx_t store_argC_id;
Qupls5_pkg::lsq_ndx_t store_argC_id1;

pregno_t [NREG_RPORTS-1:0] rf_rego;
reg [NREG_RPORTS-1:0] rf_regv;
value_t [NREG_RPORTS-1:0] rfo;
cpu_types_pkg::flags_t [NREG_RPORTS-1:0] rfo_flags;

capability_pkg::uc64_capability_t [2:0] cap_rfo;
cpu_types_pkg::flags_t [2:0] cap_rfo_flags;
pregno_t [2:0] cap_rf_reg;
pregno_t [2:0] cap_rf_rego;
reg [2:0] cap_rf_regv;

rob_ndx_t mc_orid;

// ROB - reorder buffer signals
(* keep *)
Qupls5_pkg::rob_entry_t [Qupls5_pkg::ROB_ENTRIES-1:0] rob;
(* keep *)
Qupls5_pkg::pipeline_group_hdr_t [Qupls5_pkg::ROB_ENTRIES/MWIDTH-1:0] pgh;
Qupls5_pkg::rob_bitmask_t robentry_stomp, robentry_done, pending_done;
Qupls5_pkg::rob_bitmask_t robentry_cpydst;

// BEB
Qupls5_pkg::beb_entry_t beb_buf;
reg [1:0] beb_status [0:63];

// Streams
Qupls5_pkg::stream_state_t [XSTREAMS-1:0] stream_states;
wire [XSTREAMS-1:0] dead_streams;
cpu_types_pkg::pc_stream_t kept_stream, live_stream;
always_comb
	kept_stream = pc.stream;

wire stomp_fet, stomp_ext, stomp_trn, stomp_moq1, stomp_moq2, stomp_mot;
wire stomp_dec, stomp_ren, stomp_que, stomp_quem;

// LSQ
Qupls5_pkg::lsq_entry_t [1:0] lsq [0:Qupls5_pkg::LSQ_ENTRIES-1];
Qupls5_pkg::lsq_ndx_t lq_tail, lq_head;
integer lsq_cmd_ndx;
Qupls5_pkg::lsq_cmd_t [14:0] lsq_cmd;

wire nq;
reg [3:0] wnq;

reg brtgtv;
Qupls5_pkg::pc_address_ex_t pc0_f;
Qupls5_pkg::pc_address_ex_t brtgt;
reg pc_in_sync;
reg advance_pipeline,advance_pipeline_seg2;
wire advance_extract2;
wire uoc_miss;			// micro-op cache miss
wire uop_stall;
reg do_bsr_h;
reg set_pending_ipl;
reg [5:0] next_pending_ipl;
wire rat_stallq, ren_stallq, stall_dsp;

rob_ndx_t [7:0] head;
rob_ndx_t [11:0] tails, reg_tails;
rob_ndx_t stail;
Qupls5_pkg::reg_bitmask_t reg_bitmask;
Qupls5_pkg::reg_bitmask_t Ra_bitmask;
Qupls5_pkg::reg_bitmask_t Rt_bitmask;
reg ls_bmf;		// load or store bitmask flag
Qupls5_pkg::ex_instruction_t hold_ir;
reg pack_regs;
reg [2:0] scale_regs;
rob_ndx_t [MWIDTH-1:0] grplen;
reg [MWIDTH-1:0] last;
rob_ndx_t sync_ndx;
reg sync_ndxv;
rob_ndx_t fc_ndx;
reg fc_ndxv;

Qupls5_pkg::pipeline_reg_t pr_fet0,pr_fet1,pr_fet2,pr_fet3;
Qupls5_pkg::pipeline_reg_t pr_ext0,pr_ext1,pr_ext2,pr_ext3;
Qupls5_pkg::pipeline_reg_t pr_dec0,pr_dec1,pr_dec2,pr_dec3;
Qupls5_pkg::pipeline_reg_t pr_ren0,pr_ren1,pr_ren2,pr_ren3;
Qupls5_pkg::pipeline_reg_t pr_que0,pr_que1,pr_que2,pr_que3;
/*
always_comb tails[1] = (tails[0] + 1) % Qupls5_pkg::ROB_ENTRIES;
always_comb tails[2] = (tails[0] + 2) % Qupls5_pkg::ROB_ENTRIES;
always_comb tails[3] = (tails[0] + 3) % Qupls5_pkg::ROB_ENTRIES;
always_comb tails[4] = (tails[0] + 4) % Qupls5_pkg::ROB_ENTRIES;
always_comb tails[5] = (tails[0] + 5) % Qupls5_pkg::ROB_ENTRIES;
always_comb tails[6] = (tails[0] + 6) % Qupls5_pkg::ROB_ENTRIES;
always_comb tails[7] = (tails[0] + 7) % Qupls5_pkg::ROB_ENTRIES;
always_comb tails[8] = (tails[0] + 8) % Qupls5_pkg::ROB_ENTRIES;
always_comb tails[9] = (tails[0] + 9) % Qupls5_pkg::ROB_ENTRIES;
always_comb tails[10] = (tails[0] + 10) % Qupls5_pkg::ROB_ENTRIES;
always_comb tails[11] = (tails[0] + 11) % Qupls5_pkg::ROB_ENTRIES;
*/
/*
always_comb head[1] = (head[0] + 1) % Qupls5_pkg::ROB_ENTRIES;
always_comb head[2] = (head[0] + 2) % Qupls5_pkg::ROB_ENTRIES;
always_comb head[3] = (head[0] + 3) % Qupls5_pkg::ROB_ENTRIES;
always_comb head[4] = (head[0] + 4) % Qupls5_pkg::ROB_ENTRIES;
always_comb head[5] = (head[0] + 5) % Qupls5_pkg::ROB_ENTRIES;
always_comb head[6] = (head[0] + 6) % Qupls5_pkg::ROB_ENTRIES;
always_comb head[7] = (head[0] + 7) % Qupls5_pkg::ROB_ENTRIES;
*/
Qupls5_pkg::ex_instruction_t [7:0] ex_ins;

Qupls5_pkg::decode_bus_t db0_r, db1_r, db2_r, db3_r;				// Regfetch/rename stage inputs
Qupls5_pkg::pipeline_reg_t ins4_d, ins5_d, ins6_d, ins7_d, ins8_d;
Qupls5_pkg::pipeline_reg_t ins0_que, ins1_que, ins2_que, ins3_que;
Qupls5_pkg::pipeline_group_reg_t pg_ext, pg_trn, pg_moq1, pg_moq2, pg_mot, pg_dec, pg_ren, pg_dsp, pg_reg, pg_que;

reg backout;
wire bo_wr;
aregno_t bo_areg;
pregno_t bo_preg;
pregno_t bo_nreg;

reg [3:0] predino;
rob_ndx_t predrndx;
reg [1:0] pred_tf [0:XSTREAMS-1][0:31];	// predicate was true (1) or false (2), unassigned (0)
reg [31:0] pred_alloc_map;
wire [5:0] pred_no [0:3];
reg [63:0] pred_buf [0:XSTREAMS-1];			// holds the predicate value
reg [XSTREAMS-1:0] pred_done;						// tracks if predicate is done on stream
reg [7:0] pred_ins_done [0:XSTREAMS-1];	// tracks if predicated instruction is done
always_comb
	foreach (pred_tf[n56])
		for (n57 = 0; n57 < 32; n57 = n57 + 1)
			pred_tf[n56][n57] = pred_buf[n56] >> {n57[4:0],1'b0};
reg [XSTREAMS-1:0] stream_resolved;

reg [3:0] regx0;
reg [3:0] regx1;
reg [3:0] regx2;
reg [3:0] regx3;
wire [3:0] mc_regx0;
wire [3:0] mc_regx1;
wire [3:0] mc_regx2;
wire [3:0] mc_regx3;
wire [NRSE-1:0] rs_busy [0:5];
wire [NRSE-1:0] cap_rs_busy;
Qupls5_pkg::reservation_station_entry_t [DISPATCH_WIDTH-1:0] rse;
Qupls5_pkg::cap_reservation_station_entry_t [0:0] cap_rse;
Qupls5_pkg::rob_bitmask_t [6:0] lfa;

// ALU done and idle are almost the same, but idle is sticky and set
// if the ALU is not busy, whereas done pulses at the end of an ALU
// operation.
reg sau0_idle;
reg sau0_idle1;
wire sau0_issue;
wire sau0_idle_false = FALSE;
wire xpipe0_full;
wire xpipe1_full;
wire xpipe2_full;
wire xpipe3_full;
wire xpipe4_full;
wire xpipe5_full;
always_comb
	if (sau0_idle_false)
		sau0_idle = FALSE;
	else
		sau0_idle = sau0_idle1;
reg sau0_done;
wire sau0_sc_done;		// single-cyle op done
wire sau0_sc_done2;		// pipeline delayed version of above
reg sau0_stomp;
reg xpipe0_available;
reg sau0_dataready;
Qupls5_pkg::ex_instruction_t sau0_instr;
wire sau0_div;
wire sau0_capA, sau0_capB, sau0_capC;
Qupls5_pkg::operating_mode_t sau0_om;
cpu_types_pkg::flags_t sau0_argA_flags;
cpu_types_pkg::flags_t sau0_argB_flags;
reg sau0_aRdv;
checkpt_ndx_t sau0_cp;
reg sau0_bank;
value_t sau0_cmpo;
Qupls5_pkg::pc_address_ex_t sau0_pc;
value_t [5:0] xpipe_res;
cpu_types_pkg::flags_t [5:0] xpipe_flags;
wire [255:0] cap_xpipe_res;
cpu_types_pkg::flags_t cap_xpipe_res_flags;
rob_ndx_t sau0_id;
reg sau0_idv;
wire [63:0] xpipe0_exc;
reg sau0_out;
wire sau0_ld;
reg sau0_ldd;
wire sau0_pred;
wire sau0_predz;
wire sau0_cpytgt;
wire [7:0] sau0_cptgt;
wire [7:0] xpipe0_cptgt = 8'h00;
wire [7:0] xpipe1_cptgt = 8'h00;
wire [7:0] xpipe2_cptgt = 8'h00;
wire [7:0] xpipe3_cptgt = 8'h00;
wire [7:0] xpipe4_cptgt = 8'h00;
wire [7:0] xpipe5_cptgt = 8'h00;
wire [7:0] xpipe6_cptgt = 8'h00;
Qupls5_pkg::reservation_station_entry_t xpipe0_rse, xpipe0_rse2;
Qupls5_pkg::reservation_station_entry_t xpipe1_rse, xpipe1_rse2;
Qupls5_pkg::reservation_station_entry_t xpipe2_rse, xpipe2_rse2;
Qupls5_pkg::reservation_station_entry_t xpipe3_rse, xpipe3_rse2;
Qupls5_pkg::reservation_station_entry_t xpipe4_rse, xpipe4_rse2;
Qupls5_pkg::reservation_station_entry_t xpipe5_rse, xpipe5_rse2;
Qupls5_pkg::reservation_station_entry_t [6:0] xpipe_rse;//, xpipe0_rse2;
Qupls5_pkg::reservation_station_entry_t [6:0] xpipe_rseo;//, xpipe0_rse2;
Qupls5_pkg::cap_reservation_station_entry_t cap_xpipe_rse;
Qupls5_pkg::cap_reservation_station_entry_t cap_xpipe_rseo;

reg sau1_idle;
reg sau1_idle1;
wire sau1_idle_false = FALSE;
always_comb
	if (sau1_idle_false)
		sau1_idle = FALSE;
	else
		sau1_idle = sau1_idle1;
reg sau1_done;
reg sau1_sc_done1;
wire sau1_sc_done2;		// pipeline delayed version of above
wire sau1_sc_done;		// single-cyle op done
always_ff @(posedge clk) sau1_sc_done1 <= sau1_sc_done;
reg sau1_stomp;
reg xpipe1_available;
reg sau1_dataready;
Qupls5_pkg::ex_instruction_t sau1_instr;
wire sau1_div;
wire sau1_capA, sau1_capB, sau1_capC;
Qupls5_pkg::operating_mode_t sau1_om;
reg sau1_aRdv;
checkpt_ndx_t sau1_cp;
reg sau1_bank;
value_t sau1_cmpo;
Qupls5_pkg::pc_address_ex_t sau1_pc;
rob_ndx_t sau1_id;
reg sau1_idv;
wire [63:0] xpipe1_exc;
wire [63:0] xpipe2_exc;
wire [63:0] xpipe3_exc;
wire [63:0] xpipe4_exc;
wire [63:0] xpipe5_exc;
reg sau1_out;
wire mul1_done;
value_t div1_q,div1_r;
wire div1_done,div1_dbz;
wire sau1_ld;
reg sau1_ldd;
wire sau1_pred;
wire sau1_predz;
wire sau1_cpytgt;
wire [7:0] sau1_cptgt;
Qupls5_pkg::memsz_t sau1_prc;
cpu_types_pkg::flags_t sau1_flags;
wire sau1_args_valid;

reg imul0_idle;
reg imul0_idle1;
wire imul0_full;
wire imul0_idle_false;
always_comb
	if (imul0_idle_false)
		imul0_idle = FALSE;
	else
		imul0_idle = imul0_idle1;
wire imul0_sc_done;		// single-cyle op done
wire imul0_sc_done2;		// pipeline delayed version of above
reg imul0_stomp;
reg imul0_available = 1'b1;
reg imul0_dataready;
Qupls5_pkg::ex_instruction_t imul0_instr;
wire imul0_div;
wire imul0_capA, imul0_capB, imul0_capC;
pregno_t imul0_Rt;
aregno_t imul0_aRdA, imul0_aRdB, imul0_aRdC;
pregno_t imul0_RdA;
pregno_t imul0_RtB;
pregno_t imul0_RtC;
Qupls5_pkg::operating_mode_t imul0_om;
cpu_types_pkg::flags_t imul0_argA_flags;
cpu_types_pkg::flags_t imul0_argB_flags;
reg imul0_aRdv;
checkpt_ndx_t imul0_cp;
reg [2:0] imul0_cs;
reg imul0_bank;
value_t imul0_res;
rob_ndx_t imul0_id;
reg imul0_idv;
wire [63:0] imul0_exc;
reg imul0_out;
wire imul0_ld;
reg imul0_ldd;
wire imul0_pred;
wire imul0_predz;
wire imul0_cpytgt;
wire [7:0] imul0_cptgt;
Qupls5_pkg::memsz_t imul0_prc;
cpu_types_pkg::flags_t imul0_flags;
wire imul0_args_valid;
wire [8:0] imul0_we;
Qupls5_pkg::reservation_station_entry_t imul0_rse,imul0_rse2;
Qupls5_pkg::reservation_station_entry_t idiv0_rse,idiv0_rse2;

wire idiv0_full;
wire idiv0_ld;
wire idiv0_pred;
wire idiv0_predz;
wire [7:0] idiv0_cptgt;
wire [8:0] idiv0_we;
value_t idiv0_res;
wire idiv0_done;

reg fpu0_idle;
wire fpu0_full;
wire fpu0_iq_prog_full;
wire fpu0_done;
wire fpu0_sc_done;		// single-cycle done
wire fpu0_sc_done2;		// pipeline delayed version of above
reg fpu0_done1;
reg fpu0_stomp = 1'b0;
reg fpu0_available = 1'b1;
Qupls5_pkg::ex_instruction_t fpu0_instr;
reg [2:0] fpu0_rmd;
Qupls5_pkg::operating_mode_t fpu0_om;
reg fpu0_aRdv;
pregno_t fpu0_Rt1;
aregno_t fpu0_aRd1;
reg fpu0_aRdv1;
checkpt_ndx_t fpu0_cp;
reg [2:0] fpu0_cs;
reg fpu0_bank;
Qupls5_pkg::pc_address_ex_t fpu0_pc;
value_t fpu0_resA, fpu0_resH;
value_t fpu0_resB;
value_t fpu0_resC;
double_value_t qdfpu0_res;
rob_ndx_t fpu0_id;
Qupls5_pkg::cause_code_t fpu0_exc;
reg fpu0_out;
wire fpu_done1;
reg fpu0_idv;
reg fpu0_qfext;
cpu_types_pkg::flags_t fpu0_flags;
reg [15:0] fpu0_cptgt;
wire fpu0_predz;
wire fpu0_args_valid;
Qupls5_pkg::reservation_station_entry_t fma0_rse,fma0_rse2;
Qupls5_pkg::reservation_station_entry_t fma1_rse,fma1_rse2;
Qupls5_pkg::reservation_station_entry_t fpu0_rse,fpu0_rse2;
Qupls5_pkg::reservation_station_entry_t fpu1_rse,fpu1_rse2;

reg fma0_available = 1'b1;
wire fma0_done;
wire fma0_full;
reg [8:0] fma0_we;
value_t fma0_res;
reg fma1_available = 1'b1;
wire fma1_done;
wire fma1_full;
value_t fma1_res;
reg [8:0] fma1_we;

reg fpu1_idle;
wire fpu1_full;
wire fpu1_done;
wire fpu1_sc_done;
reg fpu1_done1;
reg fpu1_stomp;
reg fpu1_available;
reg fpu1_dataready;
Qupls5_pkg::ex_instruction_t fpu1_instr;
reg [2:0] fpu1_rmd;
pregno_t fpu1_Rt, fpu1_Rt1;
aregno_t fpu1_aRdA, fpu1_aRdB, fpu1_aRdC;
pregno_t fpu1_RdA, fpu1_RdB, fpu1_RdC;
reg fpu1_aRdv, fpu1_aRdv1;
reg [2:0] fpu1_cs;
reg fpu1_bank;
Qupls5_pkg::pc_address_ex_t fpu1_pc;
value_t fpu1_resA;
value_t fpu1_resB;
value_t fpu1_resC;
rob_ndx_t fpu1_id;
Qupls5_pkg::cause_code_t fpu1_exc = Qupls5_pkg::FLT_NONE;
wire        fpu1_v;
reg fpu1_idv;
wire fpu1_qfext;
reg [15:0] fpu1_cptgt;
wire fpu1_args_valid;

wire dfpu0_full;
Qupls5_pkg::reservation_station_entry_t dfpu0_rse;

reg fcu_idle;
wire fcu_full;
reg fcu_available;
Qupls5_pkg::pipeline_reg_t fcu_instr;
Qupls5_pkg::pipeline_reg_t fcu_missir;
wire fcu_bt;
wire fcu_cjb;
reg fcu_bl;
//Qupls5_pkg::bts_t fcu_bts;
Qupls5_pkg::brclass_t fcu_brclass;
value_t fcu_argA;
value_t fcu_argB;
value_t fcu_argBr;
value_t fcu_argI;
wire fcu_aRtzA,fcu_aRtzB;
reg fcu_done;
Qupls5_pkg::pc_address_ex_t fcu_pc;
reg fcu_wrA,fcu_wrB;
reg fcu_idv;
Qupls5_pkg::cause_code_t fcu_exc;
reg fcu_state1, fcu_branch_resolved, fcu_v3, fcu_v4, fcu_v5, fcu_v6;
wire fcu_branchmiss;
Qupls5_pkg::pc_address_ex_t fcu_misspc, fcu_misspc1;
mc_address_t fcu_miss_mcip, fcu_miss_mcip1;
reg [2:0] fcu_missgrp;
reg [2:0] fcu_missino;
reg takb,takb0,takb1;
rob_ndx_t fcu_rndx;
reg fcu_new;						// new FCU operation is taking place
reg fcu_found_destination;
Qupls5_pkg::rob_bitmask_t fcu_skip_list;
wire fcu_args_valid;
rob_ndx_t fcu_m1, fcu_dst;
Qupls5_pkg::reservation_station_entry_t fcu_rse,fcu_rse0,fcu_rse1,fcu_rse2,fcu_rser;
cpu_types_pkg::value_t fcu_res,fcu_res0,fcu_res1;


wire tlb0_v, tlb1_v;

wire agen0_full;
reg agen0_done = 1'b1;
Qupls5_pkg::ex_instruction_t agen0_op;
wire agen0_virt2phys;
reg agen0_load_store;
reg agen0_amo;
wire agen0_adrv;
reg agen0_vlsndx;
rob_ndx_t agen0_id;
Qupls5_pkg::operating_mode_t agen0_om;
wire agen0_we;
value_t agen0_argA;
value_t agen0_argB;
value_t agen0_argC;
value_t agen0_argD;
value_t agen0_argC_v;
value_t agen0_argI;
value_t agen0_argM;
pc_address_t agen0_pc;
aregno_t agen0_aRa;
aregno_t agen0_aRb;
aregno_t agen0_aRc;
aregno_t agen0_aRt;
pregno_t agen0_Rc;
pregno_t agen0_Rt;
pregno_t agen0_pRc;
checkpt_ndx_t agen0_cp;
Qupls5_pkg::cause_code_t agen0_exc;
wire agen0_excv;
reg agen0_idv;
wire agen0_ldip;
wire agen0_args_valid;
Qupls5_pkg::ex_instruction_t agen0_instr;
Qupls5_pkg::reservation_station_entry_t agen0_rse;

reg agen1_done = 1'b1;
wire agen1_full;
Qupls5_pkg::ex_instruction_t agen1_op;
wire agen1_virt2phys;
reg agen1_load_store;
reg agen1_vlsndx;
wire agen1_adrv;
rob_ndx_t agen1_id;
Qupls5_pkg::operating_mode_t agen1_om;
wire agen1_we;
value_t agen1_argA;
value_t agen1_argB;
value_t agen1_argI;
value_t agen1_argM;
pc_address_t agen1_pc;
aregno_t agen1_aRa;
aregno_t agen1_aRb;
aregno_t agen1_aRt;
pregno_t agen1_Ra;
pregno_t agen1_Rb;
pregno_t agen1_Rt;
checkpt_ndx_t agen1_cp;
Qupls5_pkg::cause_code_t agen1_exc;
wire agen1_excv;
reg agen1_idv;
wire agen1_ldip;
wire agen1_args_valid;
Qupls5_pkg::ex_instruction_t agen1_instr;
Qupls5_pkg::reservation_station_entry_t agen1_rse;
reg agen0_v, agen1_v;

rob_ndx_t [3:0] regv_rndx;

reg lsq0_idle = 1'b1;
reg lsq1_idle = 1'b1;

address_t tlb0_res, tlb1_res;

wire icdp_chk;
pc_address_t icdp;
rob_ndx_t excid;
Qupls5_pkg::pc_address_ex_t excmisspc;
reg [4:0] excmissgrp;
reg excmiss;
Qupls5_pkg::ex_instruction_t excir;
reg excret;
Qupls5_pkg::pc_address_ex_t exc_ret_pc;
wire do_ret, do_call;
Qupls5_pkg::pc_address_ex_t bsr_tgt;
mc_address_t exc_ret_mcip;
Qupls5_pkg::micro_op_t exc_ret_mcir;
reg dc_get;

wire dram_avail;
Qupls5_pkg::dram_state_t dram0;	// state of the DRAM request
Qupls5_pkg::dram_state_t dram1;	// state of the DRAM request

reg [255:0] storeflags_buf;
reg [255:0] loadflags_buf;

Qupls5_pkg::dram_work_t dram0_work, dram1_work;
Qupls5_pkg::dram_oper_t dram0_oper, dram1_oper;

reg  [4:0] dram_id0;
reg  [4:0] dram_id1;
reg dram0_ack;
wire dram0_done;
reg dram0_ctag;
value_t dram0_argD;
reg dram0_ldip;
reg dram0_stomp;

reg dram1_ack;
wire dram1_done;
reg dram1_ctag;
value_t dram1_argD;
reg dram1_stomp;

reg [2:0] dramN [0:Qupls5_pkg::NDATA_PORTS-1];
reg [511:0] dramN_data [0:Qupls5_pkg::NDATA_PORTS-1];
reg [63:0] dramN_sel [0:Qupls5_pkg::NDATA_PORTS-1];
address_t dramN_addr [0:Qupls5_pkg::NDATA_PORTS-1];
address_t dramN_vaddr [0:Qupls5_pkg::NDATA_PORTS-1];
address_t dramN_paddr [0:Qupls5_pkg::NDATA_PORTS-1];
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_load;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_vload;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_vload_ndx;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_loadz;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_cload;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_cload_tags;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_store;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_vstore;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_vstore_ndx;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_cstore;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_stptr;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_ack;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_erc;
wb_tranid_t dramN_tid [0:Qupls5_pkg::NDATA_PORTS-1];
Qupls5_pkg::memsz_t dramN_memsz;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dramN_ctago;
wire [Qupls5_pkg::NDATA_PORTS-1:0] dramN_ctagi;
wire [63:0] dramN_tagsi [0:Qupls5_pkg::NDATA_PORTS-1];
rob_ndx_t [Qupls5_pkg::NDATA_PORTS-1:0] dramN_id;

wire [2:0] cmtcnt;
Qupls5_pkg::pc_address_ex_t commit_pc0, commit_pc1, commit_pc2, commit_pc3;
Qupls5_pkg::pc_address_ex_t commit_brtgt0;
Qupls5_pkg::pc_address_ex_t commit_brtgt1;
Qupls5_pkg::pc_address_ex_t commit_brtgt2;
Qupls5_pkg::pc_address_ex_t commit_brtgt3;
reg commit_br0;
reg commit_br1;
reg commit_br2;
reg commit_br3;
reg commit_ret0;
reg commit_ret1;
reg commit_ret2;
reg commit_ret3;
reg commit_jmp0;
reg commit_jmp1;
reg commit_jmp2;
reg commit_jmp3;
reg commit_call0;
reg commit_call1;
reg commit_call2;
reg commit_call3;
reg commit_takb0;
reg commit_takb1;
reg commit_takb2;
reg commit_takb3;
reg [2:0] commit_grp0;
reg [2:0] commit_grp1;
reg [2:0] commit_grp2;
reg [2:0] commit_grp3;
rob_ndx_t commit0_id;
rob_ndx_t commit1_id;
rob_ndx_t commit2_id;
rob_ndx_t commit3_id;
reg commit0_idv;
reg commit1_idv;
reg commit2_idv;
reg commit3_idv;

// CSRs
wire [63:0] tick;
reg [63:0] canary;
wire [39:0] ren_stalls, rat_stalls;
wire [39:0] cpytgts;
wire [39:0] marked_insn_count;
wire [39:0] stomped_insn;
Qupls5_pkg::cause_code_t [3:0] cause;
Qupls5_pkg::status_reg_t [ISTACK_DEPTH-1:0] sr_stack;
Qupls5_pkg::status_reg_t cr0;
Qupls5_pkg::fp_status_reg_t fpcsr, fpcsr_value;
wire [2:0] swstk = cr0.swstk;
wire paging_en = cr0.page_en;
wire pebble_en = cr0.pebble_en;
Qupls5_pkg::pc_address_ex_t [ISTACK_DEPTH-1:0] pc_stack;
reg [5:0] pending_ipl;				// pending interrupt level.
wire [5:0] im = cr0.ipl;
reg [7:0] thread_probability [0:7];
reg [63:0] asid_reg;
asid_t [3:0] asid;
assign asid[0] = asid_reg[15:0];
assign asid[1] = asid_reg[31:16];
assign asid[2] = asid_reg[47:32];
assign asid[3] = asid_reg[63:48];

always_comb
	ipl = cr0.ipl;
reg [5:0] regset = 6'd0;
reg [63:0] vcfg_num;					// numeric config
reg [63:0] vcfg_cat;					// character, address and texture config
reg [63:0] vgm;									// vector global mask
value_t vrm [0:3];						// vector restart mask
value_t vex [0:3];						// vector exception
reg [1:0] vn;
asid_t ip_asid;
Qupls5_pkg::rob_bitmask_t err_mask;
reg ERC = 1'b0;
wire [39:0] icache_cnt;
wire [39:0] iact_cnt;
wire ihito,ihit,ic_dhit,ihit2;
wire alt_ihit;
wire pe_bsdone;
reg [4:0] vl;

// vectors for 5 operating modes (debug has its own set))
Qupls5_pkg::pc_address_ex_t [4:0] kernel_vectors;
Qupls5_pkg::pc_address_ex_t [4:0] syscall_vectors;
pc_address_t active_irq_vector;
assign active_irq_vector = pc_address_t'(kernel_vectors[cr0.dbg ? 3'd4 : {1'b0,Qupls5_pkg::fnNextOm(cr0.om)}].cap.offset);

reg [31:0] carry_mod, csr_carry_mod, exc_ret_carry_mod, icarry_mod;
wire [6:0] carry_reg = 7'd92|carry_mod[25:24];

reg flush_pipeline;
wire copro_stall;
reg copro_stall1;
reg cp_stall;
reg [5:0] sync_no;
reg [5:0] fc_no;

always_ff @(posedge clk)
	fcu_branch_resolved = fcu_rse.v;


initial begin: Init
	integer i,j;

	foreach (rob[i]) begin
  	rob[i].v = INV;
	end

//	dram2 = 0;

	//
	// set up panic messages
	message[ `PANIC_NONE ]			= "NONE            ";
	message[ `PANIC_FETCHBUFBEQ ]		= "FETCHBUFBEQ     ";
	message[ `PANIC_INVALIDISLOT ]		= "INVALIDISLOT    ";
	message[ `PANIC_IDENTICALDRAMS ]	= "IDENTICALDRAMS  ";
	message[ `PANIC_OVERRUN ]		= "OVERRUN         ";
	message[ `PANIC_HALTINSTRUCTION ]	= "HALTINSTRUCTION ";
	message[ `PANIC_INVALIDMEMOP ]		= "INVALIDMEMOP    ";
	message[ `PANIC_INVALIDFBSTATE ]	= "INVALIDFBSTATE  ";
	message[ `PANIC_INVALIDIQSTATE ]	= "INVALIDIQSTATE  ";
	message[ `PANIC_BRANCHBACK ]		= "BRANCHBACK      ";
	message[ `PANIC_MEMORYRACE ]		= "MEMORYRACE      ";

end

//
// FETCH
//

Qupls5_pkg::pc_address_ex_t pc0, pc5, pc6, pc7, pc8;
reg [5:0] off0, off1, off2, off3, off4, off5, off6, off7;
Qupls5_pkg::pc_address_ex_t pc0_fet, pc1_fet, pc2_fet, pc3_fet, pc4_fet;
Qupls5_pkg::pc_address_ex_t next_pc;
mc_address_t mcip0_f;
mc_address_t mcip0_ext, mcip1_ext,mcip2_ext,mcip3_ext;
mc_address_t mcip0_ren, mcip1_ren,mcip2_ren,mcip3_ren;
mc_address_t mcip0_que, mcip1_que,mcip2_que,mcip3_que;
reg [2:0] grp_d, grp_q, grp_r;
wire [3:0] ntakb;
wire ptakb;
reg invce = 1'b0;
reg dc_invline = 1'b0;
reg dc_invall = 1'b0;
reg ic_invline = 1'b0;
reg ic_invall = 1'b0;
ICacheLine ic_cline;
ICacheLine ic_line_o;
ICacheLine ic_line_lo;
ICacheLine ic_line_hi;
ICacheLine ic_dline;

wire wr_ic;
wire ic_valid, ic_dvalid;
address_t ic_miss_adr;
asid_t ic_miss_asid;
wire [1:0] ic_wway;

wire [1023:0] ic_line;
reg insnq0,insnq1,insnq2,insnq3;
reg [MWIDTH-1:0] qd, cqd;
reg [MWIDTH-1:0] qd_x,qd_d,qd_r,qd_q;
reg [MWIDTH-1:0] next_cqd;
wire pe_allqd;
reg fetch_new;
reg fetch_new_block, fetch_new_block_x;
mmu_pkg::tlb_entry_t tlb_pc_entry;
pc_address_t pc_tlb_res;
wire pc_tlb_v;

wire [MWIDTH-1:0] pt_dec;	// predict taken branches
reg [MWIDTH-1:0] pt_q, pt_r;
reg regs;
reg [3:0] takb_pc;
reg [3:0] takb_f;
reg [3:0] takb_fet;

reg branchmiss, branchmiss_next;
reg branchmissd;
rob_ndx_t missid;
reg missid_v;

cpu_types_pkg::address_t agen0_adr, agen1_adr;
wire tlb_miss0, tlb_miss1;
wire tlb_missack;
tlb_entry_t tlb_entry1, tlb_entry;
reg stall_tlb0 =1'd0, stall_tlb1=1'd0;

seqnum_t groupno;
wire ns_stall;
wire [Qupls5_pkg::PREGS-1:0] ns_avail;

// ----------------------------------------------------------------------------
// Config validations
// ----------------------------------------------------------------------------
always_comb
begin
	$display("Qupls5 Config");
	$display("---------------");
	$display("Number of ALUs: %d", Qupls5_pkg::NSAU);
	$display("Number of FPUs: %d", Qupls5_pkg::NFPU);
	$display("Number of data ports: %d", Qupls5_pkg::NDATA_PORTS);
	if (Qupls5_pkg::SUPPORT_RENAMER) begin
		if (Qupls5_pkg::SUPPORT_RAT)
			$display("Qupls5: RAT available.");
		else begin
			$display("Qupls5: Error: RAT must be present if registers are renamed.");
			$finish;
		end
	end
	if (Qupls5_pkg::NCHECK > 32) begin
		$display("Qupls5: Error: more than 32 checkpoints configured.");
		$finish;
	end
	if (Qupls5_pkg::NCHECK < 3) begin
		$display("Qupls5: Error: not enough checkpoints configured.");	
		$finish;
	end
	if (Qupls5_pkg::PREGS > 1024) begin
		$display("Qupls5: Error: too many physical registers configured.");
		$finish;
	end
	if (Qupls5_pkg::ROB_ENTRIES < 12) begin
		$display("Qupls5: Error: ROB has too few entries.");
		$finish;
	end
	if (Qupls5_pkg::THREADS < 1) begin
		$display("Qupls5: Error: Must be at least one thread.");
		$finish;
	end
	if (Qupls5_pkg::THREADS > 8) begin
		$display("Qupls5: Error: Too many threads configured.");
		$finish;
	end
	if (Qupls5_pkg::ROB_ENTRIES > 63) begin
		$display("Qupls5: Warning: may need to alter code to support number of ROB entries.");
	end
	if (Qupls5_pkg::SUPPORT_PRED) begin
		if (Qupls5_pkg::PRED_SHADOW < 1 || Qupls5_pkg::PRED_SHADOW > 7) begin
			$display("Qupls5: Error: predicate shadow must be between 1 and 7 inclusive.");
			$finish;
		end
	end
end

// ----------------------------------------------------------------------------
// cac stage
// ----------------------------------------------------------------------------

// IRQ fifo signals
wire irq_wr_clk = clk_i;
wire irq_rd_rst;
wire irq_wr_rst;
reg advance_irq_fifo, irq_rd_en2;
reg advance_msi;
reg irq_wr_en, irq_wr_en2;
wire irq_empty;
Qupls5_pkg::irq_info_packet_t irq2;
Qupls5_pkg::irq_info_packet_t irq2_dout;
Qupls5_pkg::irq_info_packet_t irq2_din;

always_comb
begin
	irq2 = irq2_dout;
end
always_comb
	irq_rd_en2 = advance_irq_fifo & ~rst & ~irq_rd_rst;
always_comb
	irq_wr_en2 = irq_wr_en & ~rst & ~irq_rd_rst & ~irq_wr_rst;


	// This fifo to record IRQs that got disabled after already being fetched.

   // xpm_fifo_sync: Synchronous FIFO
   // Xilinx Parameterized Macro, version 2024.1

   xpm_fifo_sync #(
      .CASCADE_HEIGHT(0),            // DECIMAL
      .DOUT_RESET_VALUE("0"),        // String
      .ECC_MODE("no_ecc"),           // String
      .EN_SIM_ASSERT_ERR("warning"), // String
      .FIFO_MEMORY_TYPE("distributed"),     // String
      .FIFO_READ_LATENCY(0),         // DECIMAL
      .FIFO_WRITE_DEPTH(32),       // DECIMAL
      .FULL_RESET_VALUE(0),          // DECIMAL
      .PROG_EMPTY_THRESH(10),        // DECIMAL
      .PROG_FULL_THRESH(10),         // DECIMAL
      .RD_DATA_COUNT_WIDTH(5),       // DECIMAL
      .READ_DATA_WIDTH($bits(Qupls5_pkg::irq_info_packet_t)),          // DECIMAL
      .READ_MODE("fwft"),             // String
      .SIM_ASSERT_CHK(0),            // DECIMAL; 0=disable simulation messages, 1=enable simulation messages
      .USE_ADV_FEATURES("0000"),     // String
      .WAKEUP_TIME(0),               // DECIMAL
      .WRITE_DATA_WIDTH($bits(Qupls5_pkg::irq_info_packet_t)),         // DECIMAL
      .WR_DATA_COUNT_WIDTH(5)        // DECIMAL
   )
   irq_victim_fifo (
      .almost_empty(),   // 1-bit output: Almost Empty : When asserted, this signal indicates that
                                     // only one more read can be performed before the FIFO goes to empty.

      .almost_full(),     // 1-bit output: Almost Full: When asserted, this signal indicates that
                                     // only one more write can be performed before the FIFO is full.

      .data_valid(),       // 1-bit output: Read Data Valid: When asserted, this signal indicates
                                     // that valid data is available on the output bus (dout).

      .dbiterr(),             // 1-bit output: Double Bit Error: Indicates that the ECC decoder detected
                                     // a double-bit error and data in the FIFO core is corrupted.

      .dout(irq2_dout),            // READ_DATA_WIDTH-bit output: Read Data: The output data bus is driven
                                     // when reading the FIFO.

      .empty(irq_empty),             // 1-bit output: Empty Flag: When asserted, this signal indicates that the
                                     // FIFO is empty. Read requests are ignored when the FIFO is empty,
                                     // initiating a read while empty is not destructive to the FIFO.

      .full(),                   // 1-bit output: Full Flag: When asserted, this signal indicates that the
                                     // FIFO is full. Write requests are ignored when the FIFO is full,
                                     // initiating a write when the FIFO is full is not destructive to the
                                     // contents of the FIFO.

      .overflow(),           // 1-bit output: Overflow: This signal indicates that a write request
                                     // (wren) during the prior clock cycle was rejected, because the FIFO is
                                     // full. Overflowing the FIFO is not destructive to the contents of the
                                     // FIFO.

      .prog_empty(),       // 1-bit output: Programmable Empty: This signal is asserted when the
                                     // number of words in the FIFO is less than or equal to the programmable
                                     // empty threshold value. It is de-asserted when the number of words in
                                     // the FIFO exceeds the programmable empty threshold value.

      .prog_full(),         // 1-bit output: Programmable Full: This signal is asserted when the
                                     // number of words in the FIFO is greater than or equal to the
                                     // programmable full threshold value. It is de-asserted when the number of
                                     // words in the FIFO is less than the programmable full threshold value.

      .rd_data_count(), // RD_DATA_COUNT_WIDTH-bit output: Read Data Count: This bus indicates the
                                     // number of words read from the FIFO.

      .rd_rst_busy(irq_rd_rst),     // 1-bit output: Read Reset Busy: Active-High indicator that the FIFO read
                                     // domain is currently in a reset state.

      .sbiterr(),             // 1-bit output: Single Bit Error: Indicates that the ECC decoder detected
                                     // and fixed a single-bit error.

      .underflow(),         // 1-bit output: Underflow: Indicates that the read request (rd_en) during
                                     // the previous clock cycle was rejected because the FIFO is empty. Under
                                     // flowing the FIFO is not destructive to the FIFO.

      .wr_ack(),               // 1-bit output: Write Acknowledge: This signal indicates that a write
                                     // request (wr_en) during the prior clock cycle is succeeded.

      .wr_data_count(), // WR_DATA_COUNT_WIDTH-bit output: Write Data Count: This bus indicates
                                     // the number of words written into the FIFO.

      .wr_rst_busy(irq_wr_rst),     // 1-bit output: Write Reset Busy: Active-High indicator that the FIFO
                                     // write domain is currently in a reset state.

      .din(irq2_din),                     // WRITE_DATA_WIDTH-bit input: Write Data: The input data bus used when
                                     // writing the FIFO.

      .injectdbiterr(), // 1-bit input: Double Bit Error Injection: Injects a double bit error if
                                     // the ECC feature is used on block RAMs or UltraRAM macros.

      .injectsbiterr(), // 1-bit input: Single Bit Error Injection: Injects a single bit error if
                                     // the ECC feature is used on block RAMs or UltraRAM macros.

      .rd_en(irq_rd_en2),                 // 1-bit input: Read Enable: If the FIFO is not empty, asserting this
                                     // signal causes data (on dout) to be read from the FIFO. Must be held
                                     // active-low when rd_rst_busy is active high.

      .rst(rst),                     // 1-bit input: Reset: Must be synchronous to wr_clk. The clock(s) can be
                                     // unstable at the time of applying reset, but reset must be released only
                                     // after the clock(s) is/are stable.

      .sleep(1'b0),                 // 1-bit input: Dynamic power saving- If sleep is High, the memory/fifo
                                     // block is in power saving mode.

      .wr_clk(irq_wr_clk),               // 1-bit input: Write clock: Used for write operation. wr_clk must be a
                                     // free running clock.

      .wr_en(irq_wr_en2)                  // 1-bit input: Write Enable: If the FIFO is not full, asserting this
                                     // signal causes data (on din) to be written to the FIFO Must be held
                                     // active-low when rst or wr_rst_busy or rd_rst_busy is active high

   );

	

pc_address_t nmi_addr, irq_addr, next_hwipc, hwipc;
reg nmi, ic_nmi, nmi_fet;
reg [5:0] ic_irq, ipl_ic, ipl_fet;
reg irq_trig;
wire pe_nmi;
reg exe_nmi, exe_irq;
reg ic_irqf;
reg [7:0] irq_downcount;
reg [7:0] irq_downcount_base;
reg irq_in_pipe;
reg irq_ack_ok;
cpu_types_pkg::seqnum_t irq_sn;
wire do_commit;

always_comb
	nmi = irq_i==6'd63;
always_comb
	irq_addr = irq ? pc_address_t'(ivect_i[63:0])  : kernel_vectors[cr0.dbg ? 4 : Qupls5_pkg::fnNextOm(cr0.om)].cap.offset;
always_comb
	nmi_addr = pc_address_t'(kernel_vectors[cr0.dbg ? 4 : Qupls5_pkg::fnNextOm(cr0.om)].cap.offset);

edge_det unmied1 (.clk(clk), .rst(rst), .ce(advance_pipeline), .i(nmi), .pe(pe_nmi), .ne(), .ee());

always_ff @(posedge clk)
if (rst)
	irq_sn <= 8'h00;
else begin
	if (advance_pipeline) begin
		if (pe_nmi)
			irq_sn <= irq_sn + 2'd1;
		if (advance_msi|irq_rd_en2)
			irq_sn <= irq_sn + 2'd1;
	end
end

always_ff @(posedge clk)
if (rst)
	ic_nmi <= FALSE;
else begin
	if (advance_pipeline)
		ic_nmi <= pe_nmi;
end

always_ff @(posedge clk)
if (rst)
	ic_irqf <= FALSE;
else begin
	if (advance_pipeline) begin
		if (!irq_empty)
			ic_irqf <= irq2_dout.level > pending_ipl && cr0.mie;
		else
			ic_irqf <= irq_i > pending_ipl && cr0.mie;
	end
end

always_ff @(posedge clk)
if (rst)
	ic_irq <= 6'd0;
else begin
	if (advance_pipeline) begin
		if (!irq_empty)
			ic_irq <= irq2_dout.level;
		else
			ic_irq <= irq_i;
	end
end

// Set pending IPL to IPL of hardware interrupt. This is to disabled further
// interrupts.

always_ff @(posedge clk)
if (rst)
	pending_ipl <= 6'd63;
else begin
	// RTE and a write to the SR may reset the interrupt level.
	if (set_pending_ipl)
		pending_ipl <= next_pending_ipl;
//	if (advance_pipeline)
	else begin
		/*
		if (takb && fcu_instr.uop==Qupls5_pkg::OP_BCCU64 && fcu_instr.uop.cnd==Qupls5_pkg::CND_BOI)
			pending_ipl <= ic_irq;
		*/
		
		if (irq2_dout.level > pending_ipl && cr0.mie && !irq_empty)
			pending_ipl <= irq2_dout.level;
		else if (irq_i > pending_ipl && cr0.mie)
			pending_ipl <= irq_i;
		
	end
end

always_ff @(posedge clk)
if (rst) begin
	ipl_ic <= 6'd63;
	ipl_fet <= 6'd63;
end
else begin
	if (advance_pipeline) begin
		ipl_ic <= cr0.ipl;
		ipl_fet <= ipl_ic;
	end
end

// Advance input from either the FIFO or the MSI controller.
// Read from the outstanding IRQ fifo first.

always_ff @(posedge clk)
if (rst) begin
	advance_msi <= FALSE;
	advance_irq_fifo <= FALSE;
end
else begin
	advance_msi <= FALSE;
	advance_irq_fifo <= FALSE;
	if (irq_downcount==8'h00) begin
		if (irq2_dout.level > pending_ipl && cr0.mie && !irq_empty)
			advance_irq_fifo <= TRUE;
		else if (irq_i > pending_ipl && cr0.mie)
			advance_msi <= TRUE;
	end
end

always_comb
	irq_ack = advance_msi;


// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// NaN trace fifo
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
reg [8:0] nan_log_addr;
reg do_log_nan = 1'b0;
wire nan0 = rob[head[0]].v && cmtcnt > 3'd0 && rob[head[0]].nan;
wire nan1 = rob[head[1]].v && cmtcnt > 3'd1 && rob[head[1]].nan;
wire nan2 = rob[head[2]].v && cmtcnt > 3'd2 && rob[head[2]].nan;
wire nan3 = rob[head[3]].v && cmtcnt > 3'd3 && rob[head[3]].nan;
cpu_types_pkg::pc_address_t nan1e, nan2e;
wire log_nan = (nan0|nan1|nan2|nan3) && do_commit && cmtcnt > 3'd0 && do_log_nan;

generate begin : gNaNTrace
	if (Qupls5_pkg::SUPPORT_NAN_TRACE) begin
always_ff @(posedge clk)
if (rst|q_rst[14]) begin
	nan_log_addr <= 9'd0;;
end
else if (log_nan) begin
	case({nan3,nan2,nan1,nan0})
	4'b0000:	;
	4'b0001:
		begin
			nan1e <= rob[head[0]].op.pc.cap.offset;
			nan2e <= {$bits(cpu_types_pkg::pc_address_t){1'b0}};
			nan_log_addr <= nan_log_addr + 2'd1;
		end
	4'b0010:
		begin
			nan1e <= rob[head[1]].op.pc.cap.offset;
			nan2e <= {$bits(cpu_types_pkg::pc_address_t){1'b0}};
			nan_log_addr <= nan_log_addr + 2'd1;
		end
	4'b0011,4'b0111,4'b1011,4'b1111:
		begin
			nan1e <= rob[head[0]].op.pc.cap.offset;
			nan2e <= rob[head[1]].op.pc.cap.offset;
			nan_log_addr <= nan_log_addr + 2'd1;
		end
	4'b0100:
		begin
			nan1e <= rob[head[2]].op.pc.cap.offset;
			nan_log_addr <= nan_log_addr + 2'd1;
		end
	4'b0101,4'b1101:
		begin
			nan1e <= rob[head[0]].op.pc.cap.offset;
			nan2e <= rob[head[2]].op.pc.cap.offset;
			nan_log_addr <= nan_log_addr + 2'd1;
		end
	4'b0110,4'b1110:
		begin
			nan1e <= rob[head[1]].op.pc.cap.offset;
			nan2e <= rob[head[2]].op.pc.cap.offset;
			nan_log_addr <= nan_log_addr + 2'd1;
		end
	4'b1000:
		begin
			nan1e <= rob[head[3]].op.pc.cap.offset;
			nan_log_addr <= nan_log_addr + 2'd1;
		end
	4'b1001:
		begin
			nan1e <= rob[head[0]].op.pc.cap.offset;
			nan2e <= rob[head[3]].op.pc.cap.offset;
			nan_log_addr <= nan_log_addr + 2'd1;
		end
	4'b1010:
		begin
			nan1e <= rob[head[1]].op.pc.cap.offset;
			nan2e <= rob[head[3]].op.pc.cap.offset;
			nan_log_addr <= nan_log_addr + 2'd1;
		end
	4'b1100:
		begin
			nan1e <= rob[head[2]].op.pc.cap.offset;
			nan2e <= rob[head[3]].op.pc.cap.offset;
			nan_log_addr <= nan_log_addr + 2'd1;
		end
	endcase
end


   // xpm_memory_tdpram: True Dual Port RAM
   // Xilinx Parameterized Macro, version 2025.1

   xpm_memory_tdpram #(
      .ADDR_WIDTH_A(9),               // DECIMAL
      .ADDR_WIDTH_B(9),               // DECIMAL
      .AUTO_SLEEP_TIME(0),            // DECIMAL
      .BYTE_WRITE_WIDTH_A($bits(cpu_types_pkg::pc_address_t)*2),        // DECIMAL
      .BYTE_WRITE_WIDTH_B($bits(cpu_types_pkg::pc_address_t)),        // DECIMAL
      .CASCADE_HEIGHT(0),             // DECIMAL
      .CLOCKING_MODE("common_clock"), // String
      .ECC_BIT_RANGE("7:0"),          // String
      .ECC_MODE("no_ecc"),            // String
      .ECC_TYPE("none"),              // String
      .IGNORE_INIT_SYNTH(0),          // DECIMAL
      .MEMORY_INIT_FILE("none"),      // String
      .MEMORY_INIT_PARAM("0"),        // String
      .MEMORY_OPTIMIZATION("true"),   // String
      .MEMORY_PRIMITIVE("auto"),      // String
      .MEMORY_SIZE($bits(cpu_types_pkg::pc_address_t)*2*512),             // DECIMAL
      .MESSAGE_CONTROL(0),            // DECIMAL
      .RAM_DECOMP("auto"),            // String
      .READ_DATA_WIDTH_A($bits(cpu_types_pkg::pc_address_t)*2),         // DECIMAL
      .READ_DATA_WIDTH_B($bits(cpu_types_pkg::pc_address_t)),         // DECIMAL
      .READ_LATENCY_A(2),             // DECIMAL
      .READ_LATENCY_B(2),             // DECIMAL
      .READ_RESET_VALUE_A("0"),       // String
      .READ_RESET_VALUE_B("0"),       // String
      .RST_MODE_A("SYNC"),            // String
      .RST_MODE_B("SYNC"),            // String
      .SIM_ASSERT_CHK(0),             // DECIMAL; 0=disable simulation messages, 1=enable simulation messages
      .USE_EMBEDDED_CONSTRAINT(0),    // DECIMAL
      .USE_MEM_INIT(1),               // DECIMAL
      .USE_MEM_INIT_MMI(0),           // DECIMAL
      .WAKEUP_TIME("disable_sleep"),  // String
      .WRITE_DATA_WIDTH_A($bits(cpu_types_pkg::pc_address_t)*2),        // DECIMAL
      .WRITE_DATA_WIDTH_B($bits(cpu_types_pkg::pc_address_t)),        // DECIMAL
      .WRITE_MODE_A("no_change"),     // String
      .WRITE_MODE_B("no_change"),     // String
      .WRITE_PROTECT(1)               // DECIMAL
   )
   unan_trace_ram (
      .dbiterra(),             // 1-bit output: Status signal to indicate double bit error occurrence on the data output of port A.
      .dbiterrb(),             // 1-bit output: Status signal to indicate double bit error occurrence on the data output of port A.
      .douta(),                   // READ_DATA_WIDTH_A-bit output: Data output for port A read operations.
      .doutb(q_rd_data[14]),     // READ_DATA_WIDTH_B-bit output: Data output for port B read operations.
      .sbiterra(),             // 1-bit output: Status signal to indicate single bit error occurrence on the data output of port A.
      .sbiterrb(),             // 1-bit output: Status signal to indicate single bit error occurrence on the data output of port B.
      .addra(nan_log_addr),            // ADDR_WIDTH_A-bit input: Address for port A write and read operations.
      .addrb(q_addr[8:0]), 	         // ADDR_WIDTH_B-bit input: Address for port B write and read operations.
      .clka(clk),                     // 1-bit input: Clock signal for port A. Also clocks port B when parameter CLOCKING_MODE is "common_clock".
      .clkb(clk),                     // 1-bit input: Clock signal for port B when parameter CLOCKING_MODE is "independent_clock". Unused when
                                       // parameter CLOCKING_MODE is "common_clock".

      .dina({nan2e,nan1e}),            // WRITE_DATA_WIDTH_A-bit input: Data input for port A write operations.
      .dinb(q_wr_data),                // WRITE_DATA_WIDTH_B-bit input: Data input for port B write operations.
      .ena(log_nan),                       // 1-bit input: Memory enable signal for port A. Must be high on clock cycles when read or write operations
                                       // are initiated. Pipelined internally.

      .enb(1'b1),                       // 1-bit input: Memory enable signal for port B. Must be high on clock cycles when read or write operations
                                       // are initiated. Pipelined internally.

      .injectdbiterra(1'b0), // 1-bit input: Controls double bit error injection on input data when ECC enabled (Error injection capability
                                       // is not available in "decode_only" mode).

      .injectdbiterrb(1'b0), // 1-bit input: Controls double bit error injection on input data when ECC enabled (Error injection capability
                                       // is not available in "decode_only" mode).

      .injectsbiterra(1'b0), // 1-bit input: Controls single bit error injection on input data when ECC enabled (Error injection capability
                                       // is not available in "decode_only" mode).

      .injectsbiterrb(1'b0), // 1-bit input: Controls single bit error injection on input data when ECC enabled (Error injection capability
                                       // is not available in "decode_only" mode).

      .regcea(1'b1),                 // 1-bit input: Clock Enable for the last register stage on the output data path.
      .regceb(1'b1),                 // 1-bit input: Clock Enable for the last register stage on the output data path.
      .rsta(rst),                     // 1-bit input: Reset signal for the final port A output register stage. Synchronously resets output port
                                       // douta to the value specified by parameter READ_RESET_VALUE_A.

      .rstb(rst),                     // 1-bit input: Reset signal for the final port B output register stage. Synchronously resets output port
                                       // doutb to the value specified by parameter READ_RESET_VALUE_B.

      .sleep(1'b0),                   // 1-bit input: sleep signal to enable the dynamic power saving feature.
      .wea(log_nan),                       // WRITE_DATA_WIDTH_A/BYTE_WRITE_WIDTH_A-bit input: Write enable vector for port A input data port dina. 1 bit
                                       // wide when word-wide writes are used. In byte-wide write configurations, each bit controls the writing one
                                       // byte of dina to address addra. For example, to synchronously write only bits [15-8] of dina when
                                       // WRITE_DATA_WIDTH_A is 32, wea would be 4'b0010.

      .web(q_wr[14])                   // WRITE_DATA_WIDTH_B/BYTE_WRITE_WIDTH_B-bit input: Write enable vector for port B input data port dinb. 1 bit
                                       // wide when word-wide writes are used. In byte-wide write configurations, each bit controls the writing one
                                       // byte of dinb to address addrb. For example, to synchronously write only bits [15-8] of dinb when
                                       // WRITE_DATA_WIDTH_B is 32, web would be 4'b0010.

   );
end
else
	assign q_rd_data[14] = {$bits(cpu_types_pkg::pc_address_t){1'b0}};
end
endgenerate
						
wire ic_miss_v;
wire predicted_correctly_dec;
Qupls5_pkg::pc_address_ex_t new_address_dec;
Qupls5_pkg::pc_address_ex_t new_address_ext;
wire ic_port;
wire ftaim_full, ftadm_full;
wire icnop;
Qupls5_pkg::pc_address_ex_t icpc;
wire [2:0] igrp;
reg [7:0] length_byte;
reg [63:0] vec_dat;
always_comb vec_dat = ic_dline >> {icdp[5:0],3'd0};
reg [31:0] ic_carry_mod;
cpu_types_pkg::seqnum_t ic_irq_sn;

cpu_types_pkg::pc_stream_t [THREADS-1:0] new_stream;
wire alloc_stream;
reg alloc_irq_stream;
reg [XSTREAMS*THREADS-1:0] used_streams;
Qupls5_pkg::pc_address_ex_t [XSTREAMS*THREADS-1:0] pcs;
Qupls5_pkg::pc_address_ex_t ip;
cpu_types_pkg::pc_stream_t fet_stream;
uc64_capability_t ddc;			// default data capability
// Buffers the instruction cache line to allow fetching along alternate paths.
reg first_icache;
wire is_buffered;
wire [XSTREAMS*THREADS-1:0] buffered_streams;
wire next_is_buffered;
Qupls5_pkg::dep_stream_t [XSTREAMS-1:0] dep_stream;
cpu_types_pkg::pc_stream_t next_act_stream;
wire read2;

// Choose a stream of execution. Give precedence to streams that have
// buffered cache lines.

always_comb
	ip = pc;//pcs[fet_stream];

icache_qp5
#(
	.CORENO(CORENO),
	.CHANNEL(0),
	// Opcode to fill an empty cache line with
	.NOP({2'b0,Qupls5_pkg::OP_NOP}))
uic1
(
	.rst(rst),
	.clk(clk),
	.ce(advance_pipeline),
	.invce(invce),
	.snoop_adr(snoop_adr),
	.snoop_v(snoop_v),
	.snoop_tid(snoop_tid),
	.invall(ic_invall),
	.invline(ic_invline),
	.nop(brtgtv),
	.nop_o(icnop),
	.ip(ip),
	.ip_asid(asid[pcs[fet_stream].stream.thread]),
//	.ip(pc),
	.ip_o(icpc),
	.ihit0(ihit),
	.ihit1(ihito),
	.ihit2(ihit2),
	.ic_line_lo_o(ic_line_lo),
	.ic_line_hi_o(ic_line_hi),
	.ic_valid(ic_valid),
	.miss_vadr(ic_miss_adr),
	.miss_asid(ic_miss_asid),
	.miss_v(ic_miss_v),
	.ic_line_i(ic_line_o),
	.wway(ic_wway),
	.wr_ic(wr_ic),
	.read2(read2),
	.dp(icdp),
	.dhit_o(ic_dhit),
	.dc_line_o(ic_dline),
	.dc_valid(ic_dvalid),
	.port(ic_port),
	.port_i(1'b0)
);
always_ff @(posedge clk)
if (rst)
	first_icache <= TRUE;
else begin
	if (ihito)
		first_icache <= FALSE;
end

always_ff @(posedge clk)
if (advance_pipeline) begin
	ic_carry_mod <= icarry_mod;
end
else
	ic_carry_mod <= ic_carry_mod;
reg [2:0] uop_num_ic, iuop_num;
always_ff @(posedge clk)
if (advance_pipeline) begin
	uop_num_ic <= iuop_num;
end
else
	iuop_num <= iuop_num;
always_ff @(posedge clk)
if (rst)
	ic_irq_sn <= 8'd0;
else begin
	if (advance_pipeline) begin
		ic_irq_sn <= irq_sn;
	end
end

// ic_miss_adr is one clock in front of the translation pc_tlb_res.
// Add in a clock delay to line them up for the cache controller.
// Now registered in icache.
address_t ic_miss_adrd;
always_ff @(posedge clk)
	ic_miss_adrd <= ic_miss_adr;

wire p_override;
wire [6:0] po_bno [0:3];

icache_ctrl
#(.CORENO(CORENO),.CHANNEL(0))
icctrl1
(
	.rst(rst),
	.clk(clk),
	.wbm_req(ftaim_req),
	.wbm_resp(ftaim_resp),
	.ftam_full(ftaim_resp.rty),
	.hit(ihit),
	.tlb_v(pc_tlb_v),
	.miss_v(ic_miss_v),
	.miss_vadr(ic_miss_adr),
	.miss_padr(pc_tlb_res),
	.miss_asid(tlb_pc_entry.asid),
	.wr_ic(wr_ic),
	.read2(read2),
	.way(ic_wway),
	.line_o(ic_line_o),
	.snoop_adr(snoop_adr),
	.snoop_v(snoop_v),
	.snoop_tid(snoop_tid)
);

// Executing NMI/IRQ handler?
pc_address_t pc2;
always_comb
	pc2 = fnUcGetAddress(pc.cap);
always_comb
	exe_nmi = pc2[$bits(pc_address_t)-1:8]==nmi_addr[$bits(pc_address_t)-1:8];
always_comb
	exe_irq = pc2[$bits(pc_address_t)-1:8]==irq_addr[$bits(pc_address_t)-1:8];

// Executing IRQ handler?
always_comb
	if (exe_irq)
		irq_trig = FALSE;
	else
		irq_trig = irq;

wire btb_excv,excv_fet,excv_ext;
reg ic_excv;
Qupls5_pkg::cause_code_t btb_exc, ic_exc, exc_fet, exc_ext;

Qupls5_btb ubtb1
(
	.rst(rst),
	.clk(clk),
	.clk_en(advance_pipeline),
	.en(1'b1),
	.ihit(ihit),
	.rclk(clk),
	.micro_machine_active(1'b0),
	.igrp(igrp),
	.p_override(p_override),
	.new_address_ext(new_address_ext),
	.predicted_correctly_dec(predicted_correctly_dec),
	.new_address_dec(new_address_dec),
	.pc(pc),
	.pc0(pc0),
	.next_pc(next_pc),
	.po_bno(po_bno),
	.takb0(ntakb[0]),
	.takb1(ntakb[1]),
	.takb2(ntakb[2]),
	.takb3(ntakb[3]),
	.branchmiss(branchmissd),//branch_state == Qupls5_pkg::BS_CHKPT_RESTORED),
	.misspc(misspc),
	.commit_pc0(commit_pc0),
	.commit_brtgt0(commit_brtgt0),
	.commit_takb0(commit_takb0),
	.commit_grp0(commit_grp0),
	.commit_br0(commit_br0),
	.commit_ret0(commit_ret0),
	.commit_jmp0(commit_jmp0),
	.commit_call0(commit_call0),
	.commit_pc1(commit_pc1),
	.commit_brtgt1(commit_brtgt1),
	.commit_takb1(commit_takb1),
	.commit_grp1(commit_grp1),
	.commit_br1(commit_br1),
	.commit_ret1(commit_ret1),
	.commit_jmp1(commit_jmp1),
	.commit_call1(commit_call1),
	.commit_pc2(commit_pc2),
	.commit_brtgt2(commit_brtgt2),
	.commit_takb2(commit_takb2),
	.commit_grp2(commit_grp2),
	.commit_br2(commit_br2),
	.commit_ret2(commit_ret2),
	.commit_jmp2(commit_jmp2),
	.commit_call2(commit_call2),
	.commit_pc3(commit_pc3),
	.commit_brtgt3(commit_brtgt3),
	.commit_takb3(commit_takb3),
	.commit_grp3(commit_grp3),
	.commit_br3(commit_br3),
	.commit_ret3(commit_ret3),
	.commit_jmp3(commit_jmp3),
	.commit_call3(commit_call3),
	.act_stream(fet_stream),
	.new_stream(new_stream),
	.alloc_stream(alloc_stream),
	.free_stream(~used_streams),
	.pcs(pcs),
	.thread_probability(thread_probability),
	.dep_stream(dep_stream),
	.buffered_streams(buffered_streams),
	.excv(btb_excv),
	.exc(btb_exc),
	.next_act_stream(next_act_stream)
);

always_ff @(posedge clk)
if (rst) begin
	ic_excv <= FALSE;
	ic_exc <= Qupls5_pkg::cause_code_t'(Qupls5_pkg::FLT_NONE);
end
else begin
	if (advance_pipeline) begin
		ic_excv <= btb_excv;
		ic_exc <= btb_exc;
	end
end

wire pt0_ext, pt1_ext, pt2_ext, pt3_ext;
reg [3:0] pt_ext;
always_comb
begin
	pt_ext[0] = pt0_ext;
	pt_ext[1] = pt1_ext;
	pt_ext[2] = pt2_ext;
	pt_ext[3] = pt3_ext;
end

gselectPredictor ugsp1
(
	.rst(rst),
	.clk(clk),
	.en(1'b1),
	.xbr0(commit_br0),
	.xbr1(commit_br1),
	.xbr2(commit_br2),
	.xbr3(commit_br3),
	.xip0(commit_pc0.cap.offset), 
	.xip1(commit_pc1.cap.offset),
	.xip2(commit_pc2.cap.offset),
	.xip3(commit_pc3.cap.offset),
	.takb0(commit_takb0),
	.takb1(commit_takb1),
	.takb2(commit_takb2),
	.takb3(commit_takb3),
	.ip0(fnUcGetAddress(pc.cap.offset)),
	.predict_taken0(pt0_ext),
	.ip1(fnUcGetAddress(pc.cap.offset) + 6'd4),
	.predict_taken1(pt1_ext),
	.ip2(fnUcGetAddress(pc.cap.offset) + 6'd8),
	.predict_taken2(pt2_ext),
	.ip3(fnUcGetAddress(pc.cap.offset) + 6'd12),
	.predict_taken3(pt3_ext)
);

// Do not stomp on instructions is the PC matches the desired PC.
// The PC might be correct if the BTB picked the correct PC.

wire stomp_any = FALSE;//|robentry_stomp;
reg pcf, alt_pcf;
reg ihit3;
reg do_bsr2,do_bsr3,do_bsr4,do_bsr5,do_bsr6,do_bsr7;
always_ff @(posedge clk)
if (rst) begin
	ihit3 <= TRUE;
	do_bsr2 <= FALSE;
	do_bsr3 <= FALSE;		// only true while micro-code active
	do_bsr4 <= FALSE;		// only true while micro-code active
	do_bsr5 <= FALSE;		// only true while micro-code active
	do_bsr6 <= FALSE;		// only true while micro-code active
	do_bsr7 <= FALSE;		// only true while micro-code active
	do_bsr_h <= FALSE;
end
else begin
	if (advance_pipeline) begin
		ihit3 <= ihito;
		do_bsr2 <= do_ret;
		do_bsr3 <= FALSE;
		do_bsr4 <= do_bsr3;
		do_bsr5 <= do_bsr4;
		do_bsr6 <= do_bsr5;
		do_bsr7 <= do_bsr6;
		do_bsr_h <= ((do_ret) || do_bsr_h) && !ihit;
	end
end

Qupls5_pkg::pc_address_ex_t pc_mot;
reg branch_resolved, branch_resolved2, irq_resolved;
always_ff @(posedge clk) branch_resolved <= fcu_branch_resolved|irq_resolved;
always_ff @(posedge clk) branch_resolved2 <= branch_resolved;

// Stream state manager
Qupls5_stream_manager usm1
(
	.rst(rst),
	.clk(clk),
	.alloc(alloc_stream|alloc_irq_stream),
	.live_stream(live_stream),
	.new_stream(new_stream),
	.dead_streams(dead_streams),
	.stream_states(stream_states)
);

wire ext_do_stomp;

Qupls5_stomp ustmp1
(
	.rst(rst),
	.clk(clk),
	.clk2x(clk),
	.first_icache(FALSE),//first_icache & ~ihit),
	.ihit(is_buffered),
	.advance_icache(advance_pipeline),
	.advance_fetch(advance_pipeline),
	.advance_extract(advance_pipeline),
	.advance_mot(advance_pipeline),
	.advance_decode(advance_pipeline_seg2),
	.advance_rename(advance_pipeline_seg2),
	.advance_enqueue(advance_pipeline_seg2),
	.advance_pipeline(advance_pipeline), // currently same as above
	.found_destination(fcu_found_destination),
	.destination_rndx(fcu_dst),
	.branch_resolved(branch_resolved),
	.branchmiss(branchmissd),
	.misspc(misspc),
	.predicted_match_ext(~p_override),
	.predicted_correctly_dec(predicted_correctly_dec),
	.pc(pc),
	.pc_f(pc0_f),
	.pc_fet(pc0_fet),
	.pc_ext(pg_ext.hdr.ip),
	.pc_mot(pc_mot),
	.pc_mot2(pg_mot.hdr.ip),
	.pc_dec(pg_dec.hdr.ip),
	.pc_ren(pg_ren.hdr.ip),
	.dep_stream(dep_stream),
	.stomp_fet(stomp_fet),
	.stomp_ext(stomp_ext),
	.stomp_trn(stomp_trn),
	.stomp_moq1(stomp_moq1),
	.stomp_moq2(stomp_moq2),
	.stomp_mot(stomp_mot),
	.stomp_dec(stomp_dec),
	.stomp_ren(stomp_ren),
	.stomp_que(stomp_que),
	.stomp_quem(stomp_quem),
	.fcu_idv(fcu_rser.v),
	.fcu_id(fcu_rser.rndx),
	.missid(missid),
	.missid_v(missid_v),
	.kept_stream(kept_stream),
	.stomped(dead_streams),
	.takb(takb),
	.rob(rob),
	.robentry_stomp(robentry_stomp)
);

// qd indicates which instructions will queue in a given cycle.
always_comb
begin
	qd = {MWIDTH{1'd0}};
	if (((branchmiss && !fcu_found_destination)) && |robentry_stomp)
		;
//	else if ((ihito || mipv || mipv2 || mipv3 || mipv4) && !stallq)
	else if (advance_pipeline)
		case (~cqd)

//    4'b0000: ; // do nothing

    4'b0001:	
    	panic <= Qupls5_pkg::PANIC_INVALIDIQSTATE;
    4'b0010:	
    	panic <= Qupls5_pkg::PANIC_INVALIDIQSTATE;
    4'b0011:
    	panic <= Qupls5_pkg::PANIC_INVALIDIQSTATE;
    4'b0100:	
    	panic <= Qupls5_pkg::PANIC_INVALIDIQSTATE;
    4'b0101:
    	panic <= Qupls5_pkg::PANIC_INVALIDIQSTATE;
    4'b0110:
    	panic <= Qupls5_pkg::PANIC_INVALIDIQSTATE;
    4'b0111:
    	panic <= Qupls5_pkg::PANIC_INVALIDIQSTATE;
    4'b1000:
    	if (rob[tails[3]].v==INV)
	   		qd = 4'b1000;
	  // Cannot have an instruction in the middle that has not queued.
    4'b1001:
    	panic <= Qupls5_pkg::PANIC_INVALIDIQSTATE;
    4'b1010:
    	panic <= Qupls5_pkg::PANIC_INVALIDIQSTATE;
    4'b1011:
    	panic <= Qupls5_pkg::PANIC_INVALIDIQSTATE;
    4'b1100:
    	if (rob[tails[2]].v==INV) begin
    		qd = 4'b0100;
    		if (!pt_q[2] && !pg_ren.pr[2].op.decbus.regs) begin
    			if (rob[tails[3]].v==INV) begin
	    			qd = 4'b1100;
	    		end
	    	end
    	end
    4'b1101:
    	panic <= Qupls5_pkg::PANIC_INVALIDIQSTATE;
    4'b1110:
    	if (rob[tails[1]].v==INV) begin
    		qd = 4'b0010;
    		if (!pt_q[1] && !pg_ren.pr[1].op.decbus.regs) begin
    			if (rob[tails[2]].v==INV) begin
		    		qd = 4'b0110;
	    			if (!pt_q[2] && !pg_ren.pr[2].op.decbus.regs) begin
	    				if (rob[tails[3]].v==INV) begin
			    			qd = 4'b1110;
			    		end
			    	end
		    	end
    		end
    	end
    default:
    	if (rob[tails[0]].v==INV) begin
    		qd = 4'b0001;
    		if (!pt_q[0] && !pg_ren.pr[0].op.decbus.regs) begin
    			if (rob[tails[1]].v==INV) begin
	    			qd = 4'b0011;
	    			if (!pt_q[1] && !pg_ren.pr[1].op.decbus.regs) begin
	    				if (rob[tails[2]].v==INV) begin
			    			qd = 4'b0111;
		    				if (!pt_q[2] && !pg_ren.pr[2].op.decbus.regs) begin
		    					if (rob[tails[3]].v==INV)
				    				qd = 4'b1111;
				    		end
			    		end
			    	end
    			end
    		end
    	end
    endcase
end

// cumulative queued.
always_comb
	next_cqd = cqd | qd;
always_ff @(posedge clk)
if (rst)
	cqd <= {MWIDTH{1'd0}};
else begin
	if (advance_pipeline) begin
		cqd <= next_cqd;
		if (next_cqd == {MWIDTH{1'b1}})
			cqd <= {MWIDTH{1'd0}};
	end
end

reg allqd;
edge_det ued1 (.rst(rst), .clk(clk), .ce(advance_pipeline), .i(next_cqd=={MWIDTH{1'b1}}), .pe(pe_allqd), .ne(), .ee());

always_comb
	fetch_new = (ihito & ~hirq & (pe_allqd|allqd));
							 
/*
always_comb
	fetch_new_block = pc.pc[$bits(pc_address_t)-1:6]!=icpc.pc[$bits(pc_address_t)-1:6];
always_ff @(posedge clk)
if (advance_pipeline)
	fetch_new_block_x <= fetch_new_block;
*/

// All queued flag.

always_ff @(posedge clk)
if (rst)
	allqd <= 1'b1;
else if(advance_pipeline) begin
	if (pe_allqd & ~(ihito & ~hirq))
		allqd <= 1'b1;
	if (next_cqd=={MWIDTH{1'b1}})
		allqd <= 1'b1;
	if (branchmiss)
		allqd <= 1'b0;
end

// Instruction pointer (program counter) (Now in BTB)
// Could use the lack of a IP change to fetch from an alternate path.
// The IP will not change while micro-code is running except when a branch
// instruction is performed. The branch instruction is used to exit the
// micro-code.
/*
always_ff @(posedge clk)
if (rst) begin
	pc.stream <= 6'd1;
	pc.bno_f <= 6'd1;
	pc.pc <= RSTPC;
	pcf <= FALSE;
	stomp_fet1 = FALSE;
	stomp_ext1 = FALSE;
	icarry_mod <= 32'd0;
	iuop_num <= 3'd0;
end
else begin
	if (advance_f & !ic_stallq) begin
		pcf <= FALSE;
		iuop_num <= 3'd0;
		icarry_mod <= 32'd0;
		if (get_next_pc) begin
			if (excret) begin
				pc.pc <= exc_ret_pc;
				icarry_mod <= exc_ret_carry_mod;
				iuop_num <= exc_uop_num;
			end
			else begin
				pc <= next_pc;			// early PC predictor from BTB logic
				hwipc <= next_hwipc;
			end
		end
		else if (!pcf && (bs_done_oh || ((do_bsr || do_ret) && !fcu_found_destination))) begin
			pc <= next_pc;
			hwipc <= next_hwipc;
		end
	end
	// Prevent hang when the pipeline cannot advance because there is no room 
	// to queue, yet the IP needs to change to get out of the branch miss state.
	else begin
		if (pe_bsdone || ((do_bsr || do_ret) && !fcu_found_destination)) begin
			pc <= next_pc;
			hwipc <= next_hwipc;
			pcf <= TRUE;
		end
	end
	// Re-route the PC in event of prediction miss.
	stomp_fet1 = FALSE;
	stomp_ext1 = FALSE;
	
	if (pt_dec[0]) begin
		if (pt_dec[0] != pg_dec.pr[0].bt) begin
			pc <= pt_dec[0] ? pg_dec.pr[0].brtgt : pg_dec.pr[0].pc + 5'd8;
			stomp_fet1 = TRUE;
			stomp_ext1 = TRUE;
			if (pt_dec[0]) begin
				ins1_d_inv = TRUE;
				ins2_d_inv = TRUE;
				ins3_d_inv = TRUE;
			end
		end
	end
	else if (pt_dec[1]) begin
		if (pt_dec[1] != pg_dec.pr[1].bt) begin
			pc <= pt_dec[1] ? pg_dec.pr[1].brtgt : pg_dec.pr[1].pc + 5'd8;
			stomp_fet1 = TRUE;
			stomp_ext1 = TRUE;
			if (pt_dec[1]) begin
				ins2_d_inv = TRUE;
				ins3_d_inv = TRUE;
			end
		end
	end
	else if (pt_dec[2]) begin
		if (pt_dec[2] != pg_dec.pr[2].bt) begin
			pc <= pt_dec[2] ? pg_dec.pr[2].brtgt : pg_dec.pr[2].pc + 5'd8;
			stomp_fet1 = TRUE;
			stomp_ext1 = TRUE;
			if (pt_dec[2]) begin
				ins3_d_inv = TRUE;
			end
		end
	end
	else if (pt_dec[3]) begin
		if (pt_dec[3] != pg_dec.pr[3].bt) begin
			pc <= pt_dec[3] ? pg_dec.pr[3].brtgt : pg_dec.pr[3].pc + 5'd8;
			stomp_fet1 = TRUE;
			stomp_ext1 = TRUE;
		end
	end

end
*/
always_comb
	hirq = FALSE;//irq && !int_commit && (irq_i > cr0.ipl || irq_i==6'd63);	// NMI (63) is always recognized.

// -----------------------------------------------------------------------------
// PARSE stage (length decode)
// -----------------------------------------------------------------------------

wire [2:0] igrp2;

always_comb pc0 = pcs[fet_stream];

// -----------------------------------------------------------------------------
// -----------------------------------------------------------------------------
// "fet" stage
//
// ic_line is "raw" coming out of the cache. The cache output is not registered
// and has been muxed a couple of times. Rather than feed the output into 
// another set of multiplexors for the mux stage, it is registered at this
// point.
// -----------------------------------------------------------------------------
// -----------------------------------------------------------------------------

wire flush_fet;
Qupls5_pkg::pc_address_ex_t misspc_fet, prev_ip, prev2_ip;
wire [1023:0] ic_line_fet;
pc_address_t ic_hwipc, hwipc_fet;
wire micro_machine_active_fet;
wire [31:0] carry_mod_fet;
wire [2:0] uop_num_fet;
reg [1023:0] inj_cline;
reg irq_ic;
seqnum_t irq_sn_fet;
Qupls5_pkg::irq_info_packet_t irq_in_ic;
reg irq_fet;
Qupls5_pkg::irq_info_packet_t irq_in_fet;

always_ff @(posedge clk)
	ic_hwipc <= hwipc;
always_ff @(posedge clk)
	irq_ic <= hirq;
always_ff @(posedge clk)
	irq_in_ic <= irq_in;
always_ff @(posedge clk)
if (rst) begin
	prev_ip <= Qupls5_pkg::fnRstIP();
	/*
	prev_ip.stream <= 7'd1;
	prev_ip.cap.offset <= Qupls5_pkg::RSTPC;
	prev_ip.cap.top <= 65'h10000000000000000;
	prev_ip.cap.base <= 64'd0;
	prev_ip.cap.perms <= 24'hFFFFFF;
	prev_ip.cap.otype <= 24'hFFFFFF;
	*/
end
else begin
	if (advance_pipeline)
		prev_ip <= pc;
end
always_ff @(posedge clk)
if (rst) begin
	prev2_ip <= Qupls5_pkg::fnRstIP();
	/*
	prev_ip.stream <= 7'd1;
	prev_ip.cap.offset <= Qupls5_pkg::RSTPC;
	prev_ip.cap.top <= 65'h10000000000000000;
	prev_ip.cap.base <= 64'd0;
	prev_ip.cap.perms <= 24'hFFFFFF;
	prev_ip.cap.otype <= 24'hFFFFFF;
	*/
end
else begin
	if (advance_pipeline)
		prev2_ip <= prev_ip;
end

pregno_t pred_reg;

/*
Qupls5_instruction_buffer uib1
(
	.rst_i(rst),
	.clk_i(clk),
	.first_icache(first_icache & ~ihito),
	.ce_i(advance_pipeline),
	.invce(invce),
	.invalidate(ic_invall|ic_invline),
	.ihit_i(ihito),
	.stream_i(fet_stream),
	.ips_i(pcs),
	.ip_i(ip),
	.icip_i(icpc),
	.line_i({ic_clineh.data,ic_clinel.data}),
	.line_o(ic_line),
	.ip_o(pc_fet),
	.is_buffered_o(is_buffered),
	.next_is_buffered_o(next_is_buffered),
	.next_act_stream(next_act_stream),
	.buffered_streams(buffered_streams)
);
*/
wire [63:0] ic_ip_lo, ic_ip_hi;
assign ic_line = {ic_line_hi.data,ic_line_lo.data};
assign ic_ip_lo = ic_line_lo.vtag;
assign ic_ip_hi = ic_line_hi.vtag;
wire [63:0] fet_ip_lo;
wire [63:0] fet_ip_hi;

Qupls5_pipeline_fet_qp5 ufet1
(
	.rst(~rstcnt[9]),
	.clk(clk),
	.ihit(ihit2),//is_buffered),
	.irq_in_ic(irq_in_ic),
	.irq_ic(irq_ic),
	.irq_in_fet(irq_in_fet),
	.irq_fet(irq_fet),
	.irq_sn_ic(ic_irq_sn),
	.irq_sn_fet(irq_sn_fet),
	.en(advance_pipeline),
	.uop_num_ic(uop_num_ic),
	.uop_num_fet(uop_num_fet),
	.pc_i(icpc),//pc_fet),
	.misspc(misspc),
	.misspc_fet(misspc_fet),
	.ic_carry_mod(ic_carry_mod),
	.carry_mod_fet(carry_mod_fet),
//	.hwipc(ic_hwipc),
//	.hwipc_fet(hwipc_fet),
	.pc0_fet(pc0_fet),
	.pc1_fet(),
	.ip_lo_i(ic_ip_lo),
	.ip_hi_i(ic_ip_hi),
	.ip_lo_o(fet_ip_lo),
	.ip_hi_o(fet_ip_hi),
	.stomp_fet(1'b0),//stomp_fet),
	.kept_stream(kept_stream),
	.inject_cl(1'b0),
	.ic_line_i(ic_line),
	.inj_line_i(inj_cline),
	.ic_line_fet(ic_line_fet),
	.nmi_i(pe_nmi),
	.flush_i(flush_pipeline),
	.flush_fet(flush_fet),
	.exc_i(ic_exc),
	.excv_i(ic_excv),
	.exc_o(exc_fet),
	.excv_o(excv_fet)
);

// -----------------------------------------------------------------------------
// Instruction extract stage
// -----------------------------------------------------------------------------

wire exti_nop;	
wire [1023:0] cline_ext;
wire [2:0] uop_num_ext;
wire [MWIDTH-1:0] alloc_chkpt;
cpu_types_pkg::checkpt_ndx_t [MWIDTH-1:0] cndx;
wire restore;		// = branch_state==BS_CHKPT_RESTORE && restore_en;// && !fcu_cjb;
cpu_types_pkg::checkpt_ndx_t miss_cp;

always_ff @(posedge clk)
	takb_pc <= ntakb;
always_ff @(posedge clk)
if (advance_pipeline)
	takb_f <= takb_pc;
always_ff @(posedge clk)
if (advance_pipeline)
	takb_fet <= takb_f;

reg rob_hwi;
always_comb
begin
	rob_hwi = FALSE;
	foreach (pgh[n36])
		rob_hwi = rob_hwi | pgh[n36].hwi;
end

always_comb
	irq_in_pipe = 
		hirq | ic_irq | irq_fet | pg_ext.hdr.hwi | pg_dec.hdr.hwi | pg_ren.hdr.hwi | rob_hwi
		;

// Latency of one.
// pt_dec[0], etc. should be in line with pg_dec.pr[0], etc
Qupls5_pipeline_ext_qp5 #(.MWIDTH(MWIDTH)) uiext1
(
	.rst_i(rst),
	.clk_i(clk),
	.flush_fet(flush_fet),
	.en_i(advance_pipeline),
	.branch_resolved(branch_resolved),
	.live_stream(live_stream),
	.cline_fet(ic_line_fet),
	.cline_ext(cline_ext),
	.ssm_flag(ssm_flag),
	.irq_i(irq_i),
	.ipl_fet(ipl_fet),
	.active_irq_vector(active_irq_vector),
	.uop_num_fet(uop_num_fet),
	.uop_num_ext(uop_num_ext),
	.carry_mod_fet(carry_mod_fet),
	.kept_stream(kept_stream),
	.stomp_ext(1'b0),//stomp_ext),/*icnop||brtgtv||fetch_new_block_x*/
	.nop_o(exti_nop),
//	.nmi_i(pe_nmi),
	.irq_sn_fet(irq_sn_fet),
	.irq_in_fet(irq_in_fet),
	.irq_fet(irq_fet),
	.reglist_active(1'b0),
	.grp_i(igrp2),
	.misspc_fet(misspc_fet),
	.btb_pc(pc),	// predicted from BTB
	.pc0_fet(pc0_fet),
	.ip_lo_i(fet_ip_lo),
	.ip_hi_i(fet_ip_hi),
	.hwipc_fet(hwipc_fet),
	.micro_machine_active(1'b0),
	.branchmiss(branchmissd),//branch_state > Qupls5_pkg::BS_STATE3),
	.takb_fet(takb_fet),
	.pt_ext(pt_ext),
	.pt_dec(pt_dec),
	.p_override(p_override),
	.do_stomp(ext_do_stomp),
	.po_bno(po_bno),
	.vl(vl),
	.ls_bmf_i(ls_bmf),
	.pack_regs_i(pack_regs),
	.scale_regs_i(scale_regs),
	.regcnt_i(8'd0),
	.pg_ext(pg_ext),
	.grp_o(grp_d),
	.do_ret(do_ret),
	.do_call(do_call),
	.ret_pc(ret_pc),
	.new_address_o(new_address_ext),
	.get(dc_get),
	.new_stream(new_stream),
	.alloc_stream(alloc_stream),
	.exc_i(exc_fet),
	.excv_i(excv_fet),
	.cndx(cndx),
	.alloc_chkpt(alloc_chkpt),
	.restore(restore),
	.rst_cp(miss_cp)
);

// ----------------------------------------------------------------------------
// Micro-op translate and queue stage
// This stage takes four clocks.
// ----------------------------------------------------------------------------

wire [1023:0] cline_mot;
Qupls5_pkg::micro_op_t [MAX_MICROOPS-1:0] uop_buf;
wire [2:0] uop_mark [0:MAX_MICROOPS-1];
wire [3:0] uop_head [0:MWIDTH-1];
reg uopc_invalidate;
wire full;

// If the PC is not sequential coming out of the BTB invalidate the uop cache.
always_ff @(posedge clk)
if (rst)
	prev_pc <= {$bits(Qupls5_pkg::pc_address_ex_t){1'b0}};
else begin
	if (advance_pipeline)
		prev_pc <= pc;
end
always_comb
	uopc_invalidate = FALSE;//fnUcGetAddress(prev_pc.cap)+5'd16!=fnUcGetAddress(pc.cap);

Qupls5_pipeline_mot #(
	.COMB(1),
	.MICROOPS_PER_INSTR(MICROOPS_PER_INSTR),
	.MAX_MICROOPS(MAX_MICROOPS)
)
umot1
(
	.rst(rst),
	.clk(clk),
	.en(advance_pipeline),
	.en2(advance_pipeline_seg2),
	.branchmiss(branchmissd),
	.vcfg_num(vcfg_num),
	.vcfg_cat(vcfg_cat),
	.branch_resolved(branch_resolved),
	.live_stream(live_stream),
	.pc_mot(pc_mot),
	.stomp_trn(1'b0),//stomp_trn),
	.stomp_moq1(1'b0),//stomp_moq1),
	.stomp_moq2(1'b0),//stomp_moq2),
	.stomp_mot(1'b0),//stomp_mot),
	.cline_ext(cline_ext),
	.cline_mot(cline_mot),
	.pc_fet(pc0_fet),
	.pg_ext(pg_ext),
	.pg_trn(pg_trn),
	.pg_moq1(pg_moq1),
	.pg_moq2(pg_moq2),
	.pg_mot(pg_mot),
	.uop_buf(uop_buf),
	.uop_mark(uop_mark),
	.advance_ext(advance_extract2),	// rd_more , should maybe rename
	.head(uop_head),
	.uopc_invalidate(uopc_invalidate),
	.full(full),
	.empty(uop_stall)
);

// ----------------------------------------------------------------------------
// DECODE stage
// ----------------------------------------------------------------------------

Qupls5_pkg::ex_instruction_t [3:0] instr;
Qupls5_pkg::history_reg_map_t tags2free;
wire [3:0] freevals;
checkpt_ndx_t cndx0,cndx1,cndx2,cndx3,pcndx;		// checkpoint index for each queue slot

Qupls5_pipeline_dec_qp5 #(
	.MWIDTH(MWIDTH),
	.MICROOPS_PER_INSTR(MICROOPS_PER_INSTR),
	.MAX_MICROOPS(MAX_MICROOPS)
)
udecstg1
(
	.rst(rst),
	.clk(clk),
	.en(advance_pipeline_seg2),
	.branch_resolved(branch_resolved),
	.regFPCSR(regFPCSR),
	.cr0(cr0),
	.uop_num(uop_num_ext),
	.bo_wr(bo_wr),
	.bo_preg(bo_preg),
	.stomp_dec(1'b0),//stomp_dec),
	.stomp_ext(1'b0),//stomp_ext),
	.live_stream(live_stream),
	.kept_stream(kept_stream),
	.pg_mot(pg_mot),
	.pg_dec(pg_dec),
	.ren_rst_busy(ren_rst_busy),
	.predicted_correctly_o(predicted_correctly_dec),
	.new_address_o(new_address_dec),
	.uop_buf(uop_buf),
	.uop_mark(uop_mark),
	.uop_head(uop_head)
);

reg [NREG_WPORTS-1:0] wrport0_v;
reg [0:0] cap_wrport0_v;
reg wrport4_v;
reg wrport5_v;
reg [8:0] wrport0_we [0:NREG_WPORTS-1];
wire [8:0] wrport0_wed [0:NREG_WPORTS-1];
wire [NREG_WPORTS-1:0] wrport0_vd;
reg [8:0] wrport4_we;
reg [8:0] wrport5_we;
value_t [NREG_WPORTS-1:0] wrport0_res;
uc64_capability_t [0:0] cap_wrport0_res;
value_t wrport4_res;
value_t wrport5_res;
pregno_t [NREG_WPORTS-1:0] wrport0_Rt;
rob_ndx_t [NREG_WPORTS-1:0] wrport0_rndx;
rob_ndx_t [NREG_WPORTS-1:0] wrport0_rndxd;
pregno_t [0:0] cap_wrport0_Rt;
pregno_t wrport4_Rt;
pregno_t wrport5_Rt;
aregno_t [NREG_WPORTS-1:0] wrport0_aRt;
aregno_t wrport4_aRt;
aregno_t wrport5_aRt;
checkpt_ndx_t [NREG_WPORTS-1:0] wrport0_cp;
cpu_types_pkg::flags_t [NREG_WPORTS-1:0] wrport0_tag;
cpu_types_pkg::flags_t [0:0] cap_wrport0_tag;

wire [MWIDTH-1:0] stomps;

Qupls5_pkg::operand_t [NREG_RPORTS-1:0] rf_oper;
Qupls5_pkg::cap_operand_t [NREG_RPORTS-1:0] cap_rf_oper;
pregno_t [NREG_RPORTS-1:0] prn1,prnd;
wire [NREG_RPORTS-1:0] prnv;
wire [NREG_RPORTS-1:0] rf_regvo;
wire [NREG_RPORTS-1:0] cap_rf_regvo;
reg [NREG_RPORTS-1:0] prnvd;
wire [0:0] arnbank [NREG_RPORTS-1:0];
checkpt_ndx_t [3:0] cndx_ren;
checkpt_ndx_t pcndx_ren;

always_ff @(posedge clk)
	prnd <= prn;
always_ff @(posedge clk)
	prnvd <= prnv;

// Operand bus loading. Supplies the reservation stations.
always_ff @(posedge clk)
if (rst) begin
	foreach (rf_oper[n37]) begin
		rf_oper[n37] <= {$bits(Qupls5_pkg::operand_t){1'b0}};
		cap_rf_oper[n37] <= {$bits(Qupls5_pkg::cap_operand_t){1'b0}};
	end
end
//always_comb
else begin
	foreach (rf_oper[n37]) begin
		rf_oper[n37].pRn <= rf_rego[n37];// | ~{10{rf_regvo[n37]}};
		rf_oper[n37].val <= rfo[n37];
		rf_oper[n37].flags <= rfo_flags[n37];
		rf_oper[n37].v <= rf_regvo[n37];
//		rf_oper[n37].is_const <= FALSE;
//		rf_oper[n37].z <= FALSE;
	end
	if (SUPPORT_CAPABILITIES)
		foreach (cap_rf_oper[n37]) begin
			cap_rf_oper[n37].pRn <= cap_rf_rego[n37];
			cap_rf_oper[n37].val <= cap_rfo[n37];
			cap_rf_oper[n37].flags <= cap_rfo_flags[n37];
			cap_rf_oper[n37].v <= cap_rf_regvo[n37];
//			cap_rf_oper[n37].is_const <= FALSE;
//			cap_rf_oper[n37].z <= FALSE;
		end
//	foreach (rrl[n37])
//		rrl_r[n37] = rrl[n37];
end
/*
always_comb
begin
	arn[0] = pg_dec.pr[0].aRa; arnt[0] = 1'b0; arng[0] = 3'd0;
	arn[1] = pg_dec.pr[0].aRb; arnt[1] = 1'b0; arng[1] = 3'd0;
	arn[2] = pg_dec.pr[0].aRc; arnt[2] = 1'b0; arng[2] = 3'd0;
	arn[3] = pg_dec.pr[0].aRt; arnt[3] = 1'b1; arng[3] = 3'd0;
	
	arn[4] = pg_dec.pr[1].aRa; arnt[4] = 1'b0; arng[4] = 3'd1;
	arn[5] = pg_dec.pr[1].aRb; arnt[5] = 1'b0; arng[5] = 3'd1;
	arn[6] = pg_dec.pr[1].aRc; arnt[6] = 1'b0; arng[6] = 3'd1;
	arn[7] = pg_dec.pr[1].aRt; arnt[7] = 1'b1; arng[7] = 3'd1;
	
	arn[8] = pg_dec.pr[2].aRa; arnt[8] = 1'b0; arng[8] = 3'd2;
	arn[9] = pg_dec.pr[2].aRb; arnt[9] = 1'b0; arng[9] = 3'd2;
	arn[10] = pg_dec.pr[2].aRc; arnt[10] = 1'b0; arng[10] = 3'd2;
	arn[11] = pg_dec.pr[2].aRt; arnt[11] = 1'b1; arng[11] = 3'd2;
	
	arn[12] = pg_dec.pr[3].aRa; arnt[12] = 1'b0; arng[12] = 3'd3;
	arn[13] = pg_dec.pr[3].aRb; arnt[13] = 1'b0; arng[13] = 3'd3;
	arn[14] = pg_dec.pr[3].aRc; arnt[14] = 1'b0; arng[14] = 3'd3;
	arn[15] = pg_dec.pr[3].aRt; arnt[15] = 1'b1; arng[15] = 3'd3;

 	arn[16] = 8'h00; arnt[16] = 1'b0; arng[16] = 3'd0;
	
	arn[17] = pg_dec.pr[0].decbus.Rm; arnt[17] = 1'b0; arng[17] = 3'd0;
	arn[18] = pg_dec.pr[1].decbus.Rm; arnt[18] = 1'b0; arng[18] = 3'd1;
	arn[19] = pg_dec.pr[2].decbus.Rm; arnt[19] = 1'b0; arng[19] = 3'd2;
	arn[20] = pg_dec.pr[3].decbus.Rm; arnt[20] = 1'b0; arng[20] = 3'd3;
 	arn[21] = 8'h00; arnt[21] = 1'b0; arng[21] = 3'd4;
 	arn[22] = 8'h00; arnt[22] = 1'b0; arng[22] = 3'd4;
	arn[23] = store_argC_aReg; arnt[23] = 1'b0; arng[23] = 3'd0;

	rn_cp[0] = cndx0;
	rn_cp[1] = cndx0;
	rn_cp[2] = cndx0;
	rn_cp[3] = cndx0;
	rn_cp[17] = cndx0;
	
	rn_cp[4] = cndx1;
	rn_cp[5] = cndx1;
	rn_cp[6] = cndx1;
	rn_cp[7] = cndx1;
	rn_cp[18] = cndx1;
	
	rn_cp[8] = cndx2;
	rn_cp[9] = cndx2;
	rn_cp[10] = cndx2;
	rn_cp[11] = cndx2;
	rn_cp[19] = cndx2;

	rn_cp[12] = cndx3;
	rn_cp[13] = cndx3;
	rn_cp[14] = cndx3;
	rn_cp[15] = cndx3;
	rn_cp[20] = cndx3;


	rn_cp[16] = 4'd0;
	rn_cp[21] = 4'd0;
	rn_cp[22] = 4'd0;
	rn_cp[23] = store_argC_cndx;

end
*/
Qupls5_pkg::operand_t [NREG_WPORTS-1:0] wp;
Qupls5_pkg::operand_t [NREG_WPORTS-1:0] wp_tap [0:4];
//Qupls5_pkg::wp_hist_t wp;
//Qupls5_pkg::wp_hist_t [4:0] wp_tap [0:4];

Qupls5_pkg::cap_operand_t [0:0] cap_wp;
Qupls5_pkg::cap_operand_t [0:0] cap_wp_tap [0:4];

always_comb
begin
	foreach (wp[n49]) begin
		wp[n49] = {$bits(Qupls5_pkg::operand_t){1'b0}};
		if (SUPPORT_XPIPE[n49]) begin
			wp[n49].val = wrport0_res[n49];
			wp[n49].flags = wrport0_tag[n49];
			wp[n49].pRn = wrport0_Rt[n49];
			wp[n49].v = wrport0_v[n49];
			wp[n49].aRn = 8'd00;		// we don't know this one, but it is not needed
			wp[n49].aRnv = FALSE;
		end
	end
end
always_comb
begin
	foreach (cap_wp[n49]) begin
		cap_wp[n49] = {$bits(Qupls5_pkg::operand_t){1'b0}};
		cap_wp[n49].val = cap_wrport0_res[n49];
		cap_wp[n49].flags = cap_wrport0_tag[n49];
		cap_wp[n49].pRn = cap_wrport0_Rt[n49];
		cap_wp[n49].v = cap_wrport0_v[n49];
		cap_wp[n49].aRn = 8'd00;		// we don't know this one, but it is not needed
		cap_wp[n49].aRnv = FALSE;
	end
end
Qupls5_wp_history_tap #(.NR_WPORTS(NREG_WPORTS)) uwph1
(
	.clk(clk),
	.wp_i(wp),
	.wp_tap_o(wp_tap)
);
generate begin : gCapHT
	if (SUPPORT_CAPABILITIES)
Qupls5_cap_wp_history_tap #(.NR_WPORTS(1)) uwph1
(
	.clk(clk),
	.wp_i(cap_wp),
	.wp_tap_o(cap_wp_tap)
);
end
endgenerate

// Change 16 groups of four port requests into one big linear group. (Just wires).
// Use the first eight ports for capabilities.
// A bit under construction here.
always_comb
begin
	pRs = {32*10{1'b0}};
	pRsv = {32{1'd0}};
	for (jj = 0; jj < 32; jj = jj + 1) begin
		if (FALSE && jj < 8) begin
			pRs[jj] = cap_bRs[0][jj[1:0]];
			pRsv[jj] = cap_bRsv[0][jj[1:0]];
		end
		else begin
			// -2 comes from 8/4, first 8 ports are for caps
			pRs[jj] = bRs[jj[4:2]][jj[1:0]];
			pRsv[jj] = bRsv[jj[4:2]][jj[1:0]];
		end
	end
end

generate begin : gDRP
	case (RL_STRATEGY)
	0,
	/*
		always_comb
			foreach (rrl[n66])
				prn[n66] = rrl[n66].regno;
	*/
	1:
		// Dynamic port selection.
		// The dynamic port selector uses groups of eight registers. The minimum number
		// of fixed ports is then eight, but we only need three.
		Qupls5_read_port_select #(.FIXED_PORTS(0), .NPORTO(16), .NPORTI(32)) urps1
		(
			.rst(rst),
			.clk(clk),
			.pReg_i(pRs),
			.pRegv_i(pRsv),
			.pReg_o(prn),
			.regAck_o()
		);
	default:	;
	endcase
end
endgenerate

// Under construction
// Rearrange the port numbers with wires
always_comb
	foreach(prn[n61])
		if (n61 < 3)
			prn2[n61] = prn[n61];
		else if (n61 > 7)
			prn2[n61-5] = prn[n61];


reg vec_stallq;
reg vec_stall2;
reg room_for_que;
reg room_for_lsq_queue;
Qupls5_pkg::lsq_ndx_t lsq_head;
Qupls5_pkg::lsq_ndx_t lsq_tail, lsq_tail0;

// The pipeline is broken into two segments separated by a FIFO.
// This is needed as an instruction may expand into multiple micro operations
// which means there may be more micro-ops coming in than can be handled
// in a single clock cycle.
// The pipeline cannot move if there is no room to enqueue instructions.

always_comb
advance_pipeline =
	branchmissd || restore || (
		rstcnt[9] &&			// not resetting
		ihit &&						// and there is a hit on the instruction cache
		!sync_ndxv &&			// there is no sync instruction in the re-order buffer
		// and the FIFO is not full
		!full							// micro-op FIFO not full
	)
	;	

always_comb
advance_pipeline_seg2 = restore || (
	rstcnt[9] &&
	!sync_ndxv &&			// there is no sync instruction in the re-order buffer
	!rat_stallq &&		// not stalled on register alias
	!uop_stall &&			// and the FIFO is not empty
	room_for_que &&		// and there is room to queue
	!vec_stallq				// and there is a smij vector available
	);

always_comb vec_stallq = !(ic_dhit | ~icdp_chk);// || vec_stall2;
reg nq0,nq1,nq2,nq3;
always_comb nq0 = TRUE;
always_comb nq1 = TRUE;
always_comb nq2 = TRUE;
always_comb nq3 = TRUE;

always_comb
	cndx0 = cndx;

always_ff @(posedge clk)
if (rst) begin
	cndx_ren[0] <= {$bits(checkpt_ndx_t){1'b0}};
	cndx_ren[1] <= {$bits(checkpt_ndx_t){1'b0}};
	cndx_ren[2] <= {$bits(checkpt_ndx_t){1'b0}};
	cndx_ren[3] <= {$bits(checkpt_ndx_t){1'b0}};
	pcndx_ren <= {$bits(checkpt_ndx_t){1'b0}};
end
else begin
	if (advance_pipeline) begin
		cndx_ren[0] <= cndx[0];
		cndx_ren[1] <= cndx[1];
		cndx_ren[2] <= cndx[2];
		cndx_ren[3] <= cndx[3];
		pcndx_ren <= pcndx;
	end
end

wire [7:0] enqueue_room;

Qupls5_queue_room uqroom1
(
	.rst(rst),
	.clk(clk),
	.rob(rob),
	.head0(head[0]),
	.tails(tails),
	.room(enqueue_room)
);

wire [3:0] lsq_enqueue_room;

Qupls5_lsq_queue_room uqroom2
(
	.lsq(lsq),
	.head(lsq_head),
	.tail(lsq_tail),
	.room(lsq_enqueue_room)
);

always_comb
	room_for_que = enqueue_room > 8'd3;
always_comb
	room_for_lsq_queue = lsq_enqueue_room > 4'd0;
assign nq = !(branchmiss) && advance_pipeline && room_for_que && (!stomp_que || stomp_quem);

reg signed [$clog2(Qupls5_pkg::ROB_ENTRIES):0] cmtlen;			// Will always be >= 0
//reg signed [$clog2(Qupls5_pkg::ROB_ENTRIES):0] group_len;		// Commit group length

reg [MWIDTH-1:0] cmttlb;
wire htcolls;		// head <-> tail collision
reg cmtbr;

// When to stomp on instructions enqueuing.
// If the slot is not queuing then it is stomped on.
reg stomp0_q;
reg stomp1_q;
reg stomp2_q;
reg stomp3_q;
// Detect stomp on leading instructions due to a branch.
wire stomp0b_r = FALSE;//branch_state > Qupls5_pkg::BS_STATE3 && misspc.pc > pg_ren.pr[0].op.pc.pc;
wire stomp1b_r = FALSE;//branch_state > Qupls5_pkg::BS_STATE3 && misspc.pc > pg_ren.pr[1].op.pc.pc;
wire stomp2b_r = FALSE;//branch_state > Qupls5_pkg::BS_STATE3 && misspc.pc > pg_ren.pr[2].op.pc.pc;
wire stomp3b_r = FALSE;//branch_state > Qupls5_pkg::BS_STATE3 && misspc.pc > pg_ren.pr[3].op.pc.pc;
wire stomp0_r = /*~qd_r[0]||stomp_ren||stomp0b_r*/stomp_ren && pg_ren.pr[0].op.uop.stream!=kept_stream;
wire stomp1_r = /*~qd_r[1]||stomp_ren||stomp1b_r||*/(stomp_ren && pg_ren.pr[1].op.uop.stream!=kept_stream);// ||
//							 (pg_ren.pr[0].decbus.br && pg_ren.pr[0].bt);//pt_r[0]||MWIDTH < 2;
wire stomp2_r = /*~qd_r[2]||stomp_ren||stomp2b_r||*/(stomp_ren && pg_ren.pr[2].op.uop.stream!=kept_stream);// ||
//							 (pg_ren.pr[0].decbus.br && pg_ren.pr[0].bt) ||
//							 (pg_ren.pr[1].decbus.br && pg_ren.pr[1].bt)
//;//pt_r[0]||pt_r[1]||MWIDTH < 3;
wire stomp3_r = /*~qd_r[3]||stomp_ren||stomp3b_r||*/(stomp_ren && pg_ren.pr[3].op.uop.stream!=kept_stream);// ||
//							 (pg_ren.pr[0].decbus.br && pg_ren.pr[0].bt) ||
//							 (pg_ren.pr[1].decbus.br && pg_ren.pr[1].bt) ||
//							 (pg_ren.pr[2].decbus.br && pg_ren.pr[2].bt)
//							 ;
//;//pt_r[0]||pt_r[1]||pt_r[2]||MWIDTH < 4;
always_ff @(posedge clk)
if (rst)
	stomp0_q <= FALSE;
else begin
	if (advance_pipeline)
		stomp0_q <= stomp0_r;
end
always_ff @(posedge clk)
if (rst)
	stomp1_q <= FALSE;
else begin
	if (advance_pipeline)
		stomp1_q <= stomp1_r;
end
always_ff @(posedge clk) if (advance_pipeline) stomp2_q <= stomp2_r;
always_ff @(posedge clk) if (advance_pipeline) stomp3_q <= stomp3_r;
assign stomps[0] = ((stomp0_r|stomp_ren) /*&& pg_ren.pr[0].pc.stream!=kept_stream*/);
assign stomps[1] = ((stomp1_r|stomp_ren|pg_ren.pr[0].op.decbus.macro) /*&& pg_ren.pr[1].pc.stream!=kept_stream*/);
assign stomps[2] = ((stomp2_r|stomp_ren|pg_ren.pr[0].op.decbus.macro|pg_ren.pr[1].op.decbus.macro) /*&& pg_ren.pr[2].pc.stream!=kept_stream*/);
assign stomps[3] = ((stomp3_r|stomp_ren|pg_ren.pr[0].op.decbus.macro|pg_ren.pr[1].op.decbus.macro|pg_ren.pr[2].op.decbus.macro) /*&& pg_ren.pr[3].pc.stream!=kept_stream*/);

// Determine which instructions following a jsr/bsr should not be executed.
reg [MWIDTH-1:0] ornops;
reg [MWIDTH-1:0] jbsrnop;
wire [3:0] jbsr_pos;
flo12 unops1 (.i({11'd0,jbsrnop}), .o(jbsr_pos));	// find the first jsr/bsr

always_comb
begin
	jbsrnop = {MWIDTH{1'b0}};
	for (n38 = 0; n38 < MWIDTH; n38 = n38 + 1)
		jbsrnop[n38] = pg_ren.pr[n38].op.decbus.bsr | pg_ren.pr[n38].op.decbus.jsr;
end
// If a jsr/bsr not found, jbsr_pos will be 15 and the mask will shift off the
// end resulting in a zero.
always_comb
	ornops = ~{{8'd2 << jbsr_pos} - 1};

/*
wire ornops[0] = 1'b0;
wire ornops[1] = pg_ren.pr[0].op.decbus.bsr||pg_ren.pr[0].op.decbus.jsr;
wire ornops[2] = pg_ren.pr[0].op.decbus.bsr || pg_ren.pr[1].op.decbus.bsr || pg_ren.pr[0].op.decbus.jsr || pg_ren.pr[1].op.decbus.jsr;
wire ornops[3] = pg_ren.pr[0].op.decbus.bsr || pg_ren.pr[1].op.decbus.bsr || pg_ren.pr[2].op.decbus.bsr ||
	pg_ren.pr[0].op.decbus.jsr || pg_ren.pr[1].op.decbus.jsr || pg_ren.pr[2].op.decbus.jsr
	;
*/
/*
assign arnv[0] = !stomps[0];
assign arnv[1] = !stomps[0];
assign arnv[2] = !stomps[0];
assign arnv[3] = !stomps[0];
assign arnv[17] = !stomps[0];

assign arnv[4] = !stomps[1];
assign arnv[5] = !stomps[1];
assign arnv[6] = !stomps[1];
assign arnv[7] = !stomps[1];
assign arnv[18] = !stomps[1];

assign arnv[8] = !stomps[2];
assign arnv[9] = !stomps[2];
assign arnv[10] = !stomps[2];
assign arnv[11] = !stomps[2];
assign arnv[19] = !stomps[2];

assign arnv[12] = !stomps[3];
assign arnv[13] = !stomps[3];
assign arnv[14] = !stomps[3];
assign arnv[15] = !stomps[3];
assign arnv[20] = !stomps[3];

assign arnv[16] = 1'b1;
*/
wire [1:0] backout_st2;
pregno_t [MWIDTH-1:0] Rt0_ren;
wire [MWIDTH-1:0] Rt0_renv;

/*
always_ff @(posedge clk)
if (advance_pipeline) begin
	if (alloc0 && pg_ren.pr[0].decbus.Rt==0) begin
		$display("alloced r0");
		$finish;
	end
	if (alloc1 && pg_ren.pr[1].decbus.Rt==0) begin
		$display("alloced r0");
		$finish;
	end
	if (alloc2 && pg_ren.pr[2].decbus.Rt==0) begin
		$display("alloced r0");
		$finish;
	end
	if (alloc3 && pg_ren.pr[3].decbus.Rt==0) begin
		$display("alloced r0");
		$finish;
	end
end
*/

wire free_chkpt;
checkpt_ndx_t fchkpt;
rob_ndx_t chkpt_rndx;
always_comb
	miss_cp = rob[missid].op.uop.checkpoint;
assign cndx1 = cndx0;
assign cndx2 = cndx0;
assign cndx3 = cndx0;
wire [MWIDTH-1:0] pwr00;
pregno_t [MWIDTH-1:0] pwrra0;

wire [3:0] ns_alloc_req;
rob_ndx_t [3:0] ns_whrndx;
rob_ndx_t [3:0] ns_rndx;
pregno_t [3:0] ns_dstreg;
wire [3:0] ns_dstregv;
aregno_t [3:0] ns_areg;
reg [MWIDTH-1:0] cmtav,cmtaiv;
aregno_t [MWIDTH-1:0] cmtaa;
pregno_t [MWIDTH-1:0] cmtap;
checkpt_ndx_t [MWIDTH-1:0] cmta_cp;
value_t [MWIDTH-1:0] cmtaval;

/*
	for (n46 = 0; n46 < MWIDTH; n46 = n46 + 1) begin
		if (rob[head[n46]].op.decbus.Rdv) begin
			cmtav[n46] = do_commit && rob[head[n46]].v && cmtcnt > n46;
			cmtaiv[n46] = do_commit && rob[head[n46]].v==INV && cmtcnt > n46;
			cmtaa[n46] = rob[head[n46]].op.decbus.Rd;
			cmtap[n46] = rob[head[n46]].op.nRd;
			cmta_cp[n46] = rob[head[n46]].cndx;
			cmtaval[n46] = 64'd0;
		end
	end
*/

Qupls5_pipeline_ren #(.MWIDTH(MWIDTH)) uren1
(
	.rst(rst),
	.clk(clk),
	.en(advance_pipeline_seg2),
	.tick(tick),
	.nq(nq),
	.do_commit(do_commit),
	.restore(restore),
	.tail0(tails[0]),
	.rob(rob),
	.stomp_dec(1'b0),//stomp_dec),
	.stomp_ren(1'b0),//stomp_ren),
	.live_stream(live_stream),
	.avail_reg(ns_avail),
	.branch_resolved(fcu_branch_resolved),

	.prn_i(prn),
	.prnv(prnv),
	.Rt0_ren(Rt0_ren),
	.Rt0_renv(Rt0_renv),
	.pg_dec(pg_dec),
	.pg_ren(pg_ren),
	
	.wrport0_v(wrport0_v),
	.wrport0_aRt(wrport0_aRt),
	.wrport0_Rt(wrport0_Rt),
	.wrport0_res(wrport0_res),
	.wrport0_cp(wrport0_cp),
	
	.cmtav(cmtav),
	.cmtaiv(cmtaiv),
	.cmtaa(cmtaa),
	.cmtap(cmtap),
	.cmta_cp(cmta_cp),
	.cmtaval(cmtaval),

	.cmtbr(cmtbr),
	.tags2free(tags2free),
	.freevals(freevals),
	.fcu_id(fcu_rse.rndx),
	.backout(backout),
	.bo_wr(bo_wr),
	.bo_areg(bo_areg),
	.bo_preg(bo_preg),
	.bo_nreg(bo_nreg),
	.ren_stallq(ren_stallq),
	.rat_stallq(rat_stallq),
	
	.alloc_chkpt(alloc_chkpt),
	.cndx(cndx),
	.miss_cp(miss_cp),
	
	.pwr00(pwr00),
	.pwrra0(pwrra0),
	.prn(prn_ren)
);

wire pgh_setcp;
wire [5:0] pgh_setcp_grp;
wire [5:0] freecp_grp;

Qupls5_checkpoint_manager #(.MWIDTH(MWIDTH)) ucpm1
(
	.rst(rst),
	.clk(clk),
	.en(advance_pipeline),
	.fcu_id(fcu_rse.rndx),
	.mux_hdr_cndx(pg_ext.hdr.cndx),
	.dec_hdr_cndx(pg_dec.hdr.cndx),
	.ren_hdr_cndx(pg_ren.hdr.cndx),
	.pgh(pgh),
	.setcp(pgh_setcp),
	.setcp_grp(pgh_setcp_grp),
	.freecp(free_chkpt),
	.freecp_grp(freecp_grp),
	.alloc_chkpt(alloc_chkpt),
	.cndx(cndx),
	.restore(restore),
	.miss_cp(miss_cp)
);

/*
always_ff @(posedge clk)
begin
	db0r <= db0;
	if (brtgtv)
		db0r.v <= FALSE;
end
always_ff @(posedge clk)
begin
	db1r <= db1;
	if (brtgtv)
		db1r.v <= FALSE;
end
always_ff @(posedge clk) begin
	db2r <= db2;
	if (brtgtv)
		db2r.v <= FALSE;
end
always_ff @(posedge clk) begin
	db3r <= db3;
	if (brtgtv)
		db3r.v <= FALSE;
end
*/
always_ff @(posedge clk)
if (rst) begin
	pc0_f <= {$bits(Qupls5_pkg::pc_address_ex_t){1'b0}};
	pc0_f.cap.perms <= 16'hffff;
	pc0_f.cap.otype <= 18'h3ffff;
	pc0_f.cap.top <= 65'h10000000000000000;
	pc0_f.cap.base <= 64'd0;
	pc0_f.cap.offset <= Qupls5_pkg::RSTPC;
	pc0_f.stream.stream <= 5'd1;
	pc0_f.stream.thread <= 3'd0;
end
else begin
	if (advance_pipeline)
		pc0_f <= pc;
end

Qupls5_pkg::rob_bitmask_t rob_dispatched, rob_unimplemented, rob_cap_dispatched;
Qupls5_pkg::rob_bitmask_t rob_dispatched_stomped;
Qupls5_pkg::rob_bitmask_t rob_dispatched1, rob_cap_dispatched1;
Qupls5_pkg::rob_bitmask_t rob_dispatched2, rob_cap_dispatched2;
Qupls5_pkg::rob_bitmask_t rob_dispatched3, rob_cap_dispatched3;
//vtdl #(.WID($bits(rob_bitmask_t))) udly3(.clk(clk), .ce(1'b1), .a(4'd3), .d(rob_dispatched), .q(rob_dispatched3));
always_ff @(posedge clk)
	rob_dispatched1 <= rob_dispatched & ~rob_dispatched1;
always_ff @(posedge clk)
	rob_dispatched2 <= rob_dispatched1 & ~rob_dispatched2;
always_ff @(posedge clk)
	rob_cap_dispatched1 <= rob_cap_dispatched & ~rob_cap_dispatched1;
always_ff @(posedge clk)
	rob_cap_dispatched2 <= rob_cap_dispatched1 & ~rob_cap_dispatched2;
always_comb
	rob_dispatched3 = rob_dispatched2;
always_comb
	rob_cap_dispatched3 = rob_cap_dispatched2;

always_ff @(posedge clk)
if (advance_pipeline)
	qd_x <= qd;
always_ff @(posedge clk)
if (advance_pipeline)
	qd_d <= qd_x;
always_ff @(posedge clk)
if (advance_pipeline)
	qd_r <= qd_d;
always_ff @(posedge clk)
if (advance_pipeline)
	qd_q <= qd_r;

always_ff @(posedge clk)
if (advance_pipeline)
	pt_r[0] <= pt_dec[0];
always_ff @(posedge clk)
if (advance_pipeline)
	pt_r[1] <= pt_dec[1];
always_ff @(posedge clk)
if (advance_pipeline)
	pt_r[2] <= pt_dec[2];
always_ff @(posedge clk)
if (advance_pipeline)
	pt_r[3] <= pt_dec[3];

/*
Qupls5_pipeline_que uque1
(
	.rst(rst),
	.clk(clk),
	.en(advance_pipeline),
	.pg_reg(pg_reg),
	.pg_que(pg_que),
	.ins0_ren(pg_ren.pr[0].op),
	.ins1_ren(pg_ren.pr[1].op),
	.ins2_ren(pg_ren.pr[2].op),
	.ins3_ren(pg_ren.pr[3].op),
	.ins0_que(ins0_que),
	.ins1_que(ins1_que),
	.ins2_que(ins2_que),
	.ins3_que(ins3_que)
);
*/

always_ff @(posedge clk)
if (advance_pipeline)
	pt_q[0] <= pt_r[0];
always_ff @(posedge clk)
if (advance_pipeline)
	pt_q[1] <= pt_r[1];
always_ff @(posedge clk)
if (advance_pipeline)
	pt_q[2] <= pt_r[2];
always_ff @(posedge clk)
if (advance_pipeline)
	pt_q[3] <= pt_r[3];

always_ff @(posedge clk)
if (advance_pipeline)
	grp_q <= grp_r;
always_ff @(posedge clk)
if (advance_pipeline)
	grp_r <= grp_d;

reg sau0_wrA, sau0_wrB, sau0_wrC;
reg sau1_wrA, sau1_wrB, sau1_wrC;
reg fpu0_wrA, fpu0_wrB, fpu0_wrC;
reg fma0_wrA, fma1_wrA;
reg dram_wr0;
reg dram_wr1;
reg wt0A,wt1A,wt2A,wt4A,wt5A;
reg wt7A,wt8A,wt9A,wt10A,wt11A,wt12A;

// Do not update the register file if the architectural register is zero.
// A dud rename register is used for architectural register zero, and it
// should not be updated. The register file bypasses physical 
// register zero to zero.

// There are some pipeline delays to account for.
pregno_t sau0_pRdA2, sau0_pRdB2, sau0_pRdC2;
pregno_t sau1_pRdA2, sau1_pRdB2, sau1_pRdC2;
pregno_t imul0_pRdA2;
pregno_t fpu0_pRdA2, fpu0_pRdB2, fpu0_pRdC2;
pregno_t fpu1_pRdA2, fpu1_pRdB2, fpu1_pRdC2;
pregno_t sau0_Rt2, fpu0_Rt3, fpu1_Rt3, imul0_Rt2;
aregno_t sau0_aRdA2, fpu0_aRd3, fpu1_aRd3, imul0_aRdA2;
aregno_t sau1_aRdA2;
pregno_t sau1_Rt2;
aregno_t sau1_aRd2;
value_t sau0_resA2,sau1_resA2;
value_t fpu0_res3, fpu0_resA2;
value_t fpu1_resA2;
checkpt_ndx_t sau0_cp2, sau1_cp2, fpu0_cp2, fpu1_cp2, imul0_cp2;
wire sau0_aRdv1, sau0_aRdv2, sau1_aRdv1, sau1_aRdv2, fpu0_aRdv2;
rob_ndx_t sau0_id2, sau1_id2, fpu0_id2, imul0_id2;
Qupls5_pkg::operating_mode_t fpu0_om2, dram0_om2, dram1_om2;
Qupls5_pkg::operating_mode_t sau0_omA2, sau1_omA2, fpu0_omA2, fpu1_omA2, dram0_omA2, dram1_omA2, imul0_omA2;
Qupls5_pkg::operating_mode_t sau0_omB2, sau1_omB2, fpu0_omB2, fpu1_omB2, dram0_omB2, dram1_omB2;
Qupls5_pkg::operating_mode_t sau0_omC2, sau1_omC2, fpu0_omC2, fpu1_omC2;

// ALU #0 signals

vtdl #(1) 							udlyal5 (.clk(clk), .ce(1'b1), .a(4'd0), .d(sau0_sc_done), .q(sau0_sc_done2) );
vtdl #($bits(rob_ndx_t))	udlyal6 (.clk(clk), .ce(1'b1), .a(4'd0), .d(sau0_id), .q(sau0_id2) );
vtdl #($bits(checkpt_ndx_t)) udlyal7 (.clk(clk), .ce(1'b1), .a(4'd0), .d(sau0_cp), .q(sau0_cp2) );

// ALU #1 signals

vtdl #(1) 							udlyal15 (.clk(clk), .ce(1'b1), .a(4'd0), .d(sau1_sc_done), .q(sau1_sc_done2) );
vtdl #($bits(rob_ndx_t))	udlyal16 (.clk(clk), .ce(1'b1), .a(4'd0), .d(sau1_id), .q(sau1_id2) );
vtdl #($bits(checkpt_ndx_t)) udlyal17 (.clk(clk), .ce(1'b1), .a(4'd0), .d(sau1_cp), .q(sau1_cp2) );

//vtdl #($bits(value_t))  udlyal4 (.clk(clk), .ce(1'b1), .a(4'd0), .d(xpipe_res[0]), .q(sau0_res2) );
// FPU #0 signals

vtdl #(1) 							udlyfp5 (.clk(clk), .ce(1'b1), .a(4'd0), .d(fpu0_sc_done), .q(fpu0_sc_done2) );
vtdl #($bits(rob_ndx_t))	udlyfp6 (.clk(clk), .ce(1'b1), .a(4'd0), .d(fpu0_id), .q(fpu0_id2) );
vtdl #($bits(checkpt_ndx_t)) udlyfp7 (.clk(clk), .ce(1'b1), .a(4'd0), .d(fpu0_cp), .q(fpu0_cp2) );
vtdl #($bits(Qupls5_pkg::operating_mode_t))	udlyfp8 (.clk(clk), .ce(1'b1), .a(4'd0), .d(fpu0_om), .q(fpu0_om2) );


// Compute write enable.
// When the unit is finished, and it is not architectural register zero.
always_comb fpu0_wrA = !fpu0_rse2.aRdv && Qupls5_pkg::NFPU > 0;
always_comb fma0_wrA = fma0_done && !fma0_rse2.aRdv && Qupls5_pkg::NFPU > 0;
always_comb fma1_wrA = fma1_done && !fma1_rse2.aRdv && Qupls5_pkg::NFPU > 1;
always_comb dram_wr0 = dram0_oper.oper.v && dram0_oper.oper.aRnv;
always_comb dram_wr1 = dram1_oper.oper.v && dram1_oper.oper.aRnv && Qupls5_pkg::NDATA_PORTS > 1;
always_comb fcu_wrA = 1'b0;

wire [8:0] xpipe0_we;
wire [8:0] xpipe1_we;
wire [8:0] xpipe2_we;
wire [8:0] xpipe3_we;
wire [8:0] xpipe4_we;
wire [8:0] xpipe5_we;
wire [32:0] cap_xpipe_we;
wire xpipe4_done;
wire xpipe5_done;
wire xpipe4_stall;
wire xpipe5_stall;

wire [8:0] fpu0_we;
wire [8:0] fpu1_we;
reg [8:0] dram0_we;
reg [8:0] dram1_we;
wire [8:0] fcu_we;

always_ff @(posedge clk) dram0_we = {wt10A,8'hFF} & {9{dram_wr0}};
always_ff @(posedge clk) dram1_we = {wt11A,8'hFF} & {9{dram_wr1}} & {9{Qupls5_pkg::NDATA_PORTS > 1}};

always_comb wt0A = !xpipe_rseo[0].aRdv;
always_comb wt1A = !xpipe_rseo[1].aRdv && Qupls5_pkg::NSAU > 1;
always_comb wt7A = fcu_done && !fcu_aRtzA;
always_comb wt10A = dram0_oper.oper.v && dram0_oper.oper.aRnv;
always_comb wt11A = dram1_oper.oper.v && dram1_oper.oper.aRnv && Qupls5_pkg::NDATA_PORTS > 1;
always_comb wt12A = !fpu0_rse2.aRdv && !fpu0_idle && Qupls5_pkg::NFPU > 0;


// Functional unit result queues management variables.
reg [6:0] fuq_empty;
wire [4:0] frq_upd [0:NREG_WPORTS-1];
reg [6:0] fuq_rd;
wire [8:0] fuq_we [0:12];
pregno_t [6:0] fuq_pRt;
aregno_t [6:0] fuq_aRt;
wire [7:0] fuq_tag [0:6];
value_t [6:0] fuq_res;
rob_ndx_t [6:0] fuq_rndx;
cpu_types_pkg::checkpt_ndx_t fuq_cp [0:6];

reg cap_fuq_rd;
wire cap_fuq_empty;
wire [32:0] cap_fuq_we;
pregno_t cap_fuq_pRt;
aregno_t cap_fuq_aRt;
wire [7:0] cap_fuq_tag;
wire [255:0] cap_fuq_res;
cpu_types_pkg::checkpt_ndx_t cap_fuq_cp;
wire cap_xpipe_full;

// Look for queues containing values, and select from a queue using a rotating selector.

generate begin : gFrqSelect
	if (Qupls5_pkg::NFRQ > NREG_WPORTS)
		Qupls5_frq_select
		#(
			.NFRQ(Qupls5_pkg::NFRQ),
			.NWRITE_PORTS(NREG_WPORTS)
		)
		ufrqsel1
		(
			.rst(rst),
			.clk(clk),
			.frq_empty(fuq_empty),
			.upd(frq_upd),
			.upd_bitmap(fuq_rd)
		);
	else begin
		assign fuq_rd = {NREG_WPORTS{1'b1}};
	end
end
endgenerate


// Read the next queue entry for the queue just used to update the register file.

// Queue the outputs of the functional units.
// Results that have been stomped on are not queued.

Qupls5_func_result_queue ufrq0
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[0]),
	.we_i(xpipe0_we),
	.rse_i(xpipe_rseo[0]),
	.tag_i(xpipe_flags[0]),
	.res_i(xpipe_res[0]),
	.we_o(fuq_we[0]),
	.pRt_o(fuq_pRt[0]),
	.aRt_o(fuq_aRt[0]),
	.tag_o(fuq_tag[0]),
	.res_o(fuq_res[0]),
	.cp_o(fuq_cp[0]),
	.rndx_o(fuq_rndx[0]),
	.empty(fuq_empty[0]),
	.full(xpipe0_full)
);

Qupls5_func_result_queue ufrq1
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[1]),
	.we_i(xpipe1_we),
	.rse_i(xpipe_rseo[1]),
	.tag_i(xpipe_flags[1]),
	.res_i(xpipe_res[1]),
	.we_o(fuq_we[1]),
	.pRt_o(fuq_pRt[1]),
	.aRt_o(fuq_aRt[1]),
	.tag_o(fuq_tag[1]),
	.res_o(fuq_res[1]),
	.cp_o(fuq_cp[1]),
	.rndx_o(fuq_rndx[1]),
	.empty(fuq_empty[1]),
	.full(xpipe1_full)
);

generate begin : gFRQ2
	if (SUPPORT_XPIPE2)
Qupls5_func_result_queue ufrq2
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[2]),
	.we_i(xpipe2_we),
	.rse_i(xpipe_rseo[2]),
	.tag_i(xpipe_flags[2]),
	.res_i(xpipe_res[2]),
	.we_o(fuq_we[2]),
	.pRt_o(fuq_pRt[2]),
	.aRt_o(fuq_aRt[2]),
	.tag_o(fuq_tag[2]),
	.res_o(fuq_res[2]),
	.cp_o(fuq_cp[2]),
	.rndx_o(fuq_rndx[2]),
	.empty(fuq_empty[2]),
	.full(xpipe2_full)
);
else
	assign fuq_empty[2]=1'b1;
end
endgenerate

generate begin : gFRQ3
	if (SUPPORT_XPIPE3)
Qupls5_func_result_queue ufrq3
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[3]),
	.we_i(xpipe3_we),
	.rse_i(xpipe_rseo[3]),
	.tag_i(xpipe_flags[3]),
	.res_i(xpipe_res[3]),
	.we_o(fuq_we[3]),
	.pRt_o(fuq_pRt[3]),
	.aRt_o(fuq_aRt[3]),
	.tag_o(fuq_tag[3]),
	.res_o(fuq_res[3]),
	.cp_o(fuq_cp[3]),
	.rndx_o(fuq_rndx[3]),
	.empty(fuq_empty[3]),
	.full(xpipe3_full)
);
else
	assign fuq_empty[3]=1'b1;
end
endgenerate

generate begin : gFRQ4
	if (SUPPORT_XPIPE4)
Qupls5_func_result_queue ufrq4
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[4]),
	.we_i(xpipe4_we),
	.rse_i(xpipe_rseo[4]),
	.tag_i(xpipe_flags[4]),
	.res_i(xpipe_res[4]),
	.we_o(fuq_we[4]),
	.pRt_o(fuq_pRt[4]),
	.aRt_o(fuq_aRt[4]),
	.tag_o(fuq_tag[4]),
	.res_o(fuq_res[4]),
	.cp_o(fuq_cp[4]),
	.rndx_o(fuq_rndx[4]),
	.empty(fuq_empty[4]),
	.full(xpipe4_full)
);
else
	assign fuq_empty[4]=1'b1;
end
endgenerate

generate begin : gFRQ5
	if (SUPPORT_XPIPE5)
Qupls5_func_result_queue ufrq5
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[5]),
	.we_i(xpipe5_we),
	.rse_i(xpipe_rseo[5]),
	.tag_i(xpipe_flags[5]),
	.res_i(xpipe_res[5]),
	.we_o(fuq_we[5]),
	.pRt_o(fuq_pRt[5]),
	.aRt_o(fuq_aRt[5]),
	.tag_o(fuq_tag[5]),
	.res_o(fuq_res[5]),
	.cp_o(fuq_cp[5]),
	.rndx_o(fuq_rndx[5]),
	.empty(fuq_empty[5]),
	.full(xpipe5_full)
);
else
	assign fuq_empty[5]=1'b1;
end
endgenerate


generate begin : gCAPFRQ
	if (SUPPORT_CAPABILITIES)
Qupls5_cap_func_result_queue ucapfrq1
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(cap_fuq_rd),
	.we_i(cap_xpipe_we),
	.rse_i(cap_xpipe_rseo),
	.tag_i(cap_xpipe_flags),
	.res_i(cap_xpipe_res),
	.we_o(cap_fuq_we),
	.pRt_o(cap_fuq_pRt),
	.aRt_o(cap_fuq_aRt),
	.tag_o(cap_fuq_tag),
	.res_o(cap_fuq_res),
	.cp_o(cap_fuq_cp),
	.empty(cap_fuq_empty),
	.full(cap_xpipe_full)
);
	else begin
		assign cap_fuq_we = 33'd0;
		assign cap_fuq_pRt = 9'd0;
		assign cap_fuq_aRt = 9'd0;
		assign cap_fuq_tag = 8'b0;
		assign cap_fuq_res = 256'd0;
		assign cap_fuq_cp = 1'b0;
		assign cap_fuq_empty = TRUE;
		assign cap_xpipe_full = FALSE;
	end
end
endgenerate

// There is a two cycle delay before the register is marked valid. The
// instruction is not done until the register is marked valid.
generate begin : gWrd
	for (g = 0; g < NREG_WPORTS; g = g + 1) begin
		delay2 #(9) udly_we (.clk(clk), .ce(1'b1), .i(wrport0_we[g]), .o(wrport0_wed[g]));
		delay2 #(1) udly_v (.clk(clk), .ce(1'b1), .i(wrport0_v[g]), .o(wrport0_vd[g]));
	end
end
endgenerate
delay2 #($bits(rob_ndx_t)*NREG_WPORTS) udly_rndx (.clk(clk), .ce(1'b1), .i(wrport0_rndx), .o(wrport0_rndxd));

// IMUL
// When doing a multiply we know the result will not be a capability, so the
// tag is simply defaulted to zero.

/*
Qupls5_func_result_queue ufrq2
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[2]),
	.we_i(imul0_we),
	.rse_i(imul0_rse2),
	.tag_i(8'h0),
	.res_i(imul0_res),
	.we_o(fuq_we[2]),
	.pRt_o(fuq_pRt[2]),
	.aRt_o(fuq_aRt[2]),
	.tag_o(fuq_tag[2]),
	.res_o(fuq_res[2]),
	.cp_o(fuq_cp[2]),
	.empty(fuq_empty[2]),
	.full(imul0_full)
);
*/
/*
assign fuq_we[2] = 9'd0;
assign fuq_pRt[2] = 8'd0;
assign fuq_aRt[2] = 7'd0;
assign fuq_tag[2] = 8'b0;
assign fuq_res[2] = 64'd0;
assign fuq_cp[2] = 4'd0;
assign fuq_empty[2] = 1'b1;
*/
// IDIV
// When doing a divide we know the result will not be a capability, so the
// tag is simply defaulted to zero.
/*
generate begin : gDivFRQ
if (Qupls5_pkg::SUPPORT_IDIV) begin
Qupls5_func_result_queue ufrq3
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[3]),
	.we_i(idiv0_we),
	.rse_i(idiv0_rse2),
	.tag_i(8'h00),
	.res_i(idiv0_res),
	.we_o(fuq_we[3]),
	.pRt_o(fuq_pRt[3]),
	.aRt_o(fuq_aRt[3]),
	.tag_o(fuq_tag[3]),
	.res_o(fuq_res[3]),
	.cp_o(fuq_cp[3]),
	.empty(fuq_empty[3]),
	.full(idiv0_full)
);
end
else begin
	assign fuq_we[3] = 9'd0;
	assign fuq_pRt[3] = 8'd0;
	assign fuq_aRt[3] = 7'd0;
	assign fuq_tag[3] = 8'b0;
	assign fuq_res[3] = 64'd0;
	assign fuq_cp[3] = 4'd0;
	assign fuq_empty[3] = 1'b1;
end
end
endgenerate
*/
// When doing a multiply we know the result will not be a capability, so the
// tag is simply defaulted to zero.
/*
generate begin : gFMAFRQ
if (Qupls5_pkg::NFMA > 0) begin
Qupls5_func_result_queue ufrq4
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[4]),
	.we_i(fma0_we),
	.rse_i(fma0_rse2),
	.tag_i(8'h00),
	.res_i(fma0_res),
	.we_o(fuq_we[4]),
	.pRt_o(fuq_pRt[4]),
	.aRt_o(fuq_aRt[4]),
	.tag_o(fuq_tag[4]),
	.res_o(fuq_res[4]),
	.cp_o(fuq_cp[4]),
	.empty(fuq_empty[4]),
	.full(fma0_full)
);
end
else begin
	assign fuq_we[4] = 9'd0;
	assign fuq_pRt[4] = 8'd0;
	assign fuq_aRt[4] = 7'd0;
	assign fuq_tag[4] = 8'b0;
	assign fuq_res[4] = 64'd0;
	assign fuq_cp[4] = 4'd0;
	assign fuq_empty[4] = 1'b1;
end
if (Qupls5_pkg::NFMA > 1) begin
Qupls5_func_result_queue ufrq5
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[5]),
	.we_i(fma1_we),
	.rse_i(fma1_rse2),
	.tag_i(8'h00),
	.res_i(fma1_res),
	.we_o(fuq_we[5]),
	.pRt_o(fuq_pRt[5]),
	.aRt_o(fuq_aRt[5]),
	.tag_o(fuq_tag[5]),
	.res_o(fuq_res[5]),
	.cp_o(fuq_cp[5]),
	.empty(fuq_empty[5]),
	.full(fma1_full)
);
end
else begin
	assign fuq_we[5] = 9'd0;
	assign fuq_pRt[5] = 8'd0;
	assign fuq_aRt[5] = 7'd0;
	assign fuq_tag[5] = 8'b0;
	assign fuq_res[5] = 64'd0;
	assign fuq_cp[5] = 4'd0;
	assign fuq_empty[5] = 1'b1;
end
end
endgenerate
*/
/*
assign fuq_empty[6] = TRUE;
assign fuq_pRt[6] = 10'd0;
assign fuq_aRt[6] = 8'd0;
assign fuq_we[6] = 9'd0;
assign fuq_tag[6] = 8'd0;
assign fuq_res[6] = value_zero;
assign fuq_cp[6] = 4'd0;
*/
/*
Qupls5_func_result_queue ufrq7
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[7]),
	.we_i(fcu_we),
	.rse_i(fcu_rse2),
	.tag_i({8'd0}),
	.res_i(fcu_res),//rse.arg[0].val),//resA2),
	.we_o(fuq_we[7]),
	.pRt_o(fuq_pRt[7]),
	.aRt_o(fuq_aRt[7]),
	.tag_o(fuq_tag[7]),
	.res_o(fuq_res[7]),
	.cp_o(fuq_cp[7]),
	.empty(fuq_empty[7]),
	.full(fcu_full)
);
*/
/*
assign fuq_empty[7] = TRUE;
assign fuq_pRt[7] = 10'd0;
assign fuq_aRt[7] = 8'd0;
assign fuq_we[7] = 9'd0;
assign fuq_tag[7] = 8'd0;
assign fuq_res[7] = value_zero;
assign fuq_cp[7] = 4'd0;
*/

Qupls5_pkg::reservation_station_entry_t dram0_rse;
always_comb
begin
	dram0_rse.aRd = dram0_oper.oper.aRn;
	dram0_rse.nRd = dram0_oper.oper.pRn;
	dram0_rse.rndx = dram0_oper.rndx;
	dram0_rse.cndx = dram0_oper.cndx;
end

Qupls5_pkg::reservation_station_entry_t dram1_rse;
always_comb
begin
	dram1_rse.aRd = dram1_oper.oper.aRn;
	dram1_rse.nRd = dram1_oper.oper.pRn;
	dram1_rse.rndx = dram1_oper.rndx;
	dram1_rse.cndx = dram1_oper.cndx;
end
/*
assign fuq_empty[8] = TRUE;
assign fuq_pRt[8] = 10'd0;
assign fuq_aRt[8] = 8'd0;
assign fuq_we[8] = 9'd0;
assign fuq_tag[8] = 8'd0;
assign fuq_res[8] = value_zero;
assign fuq_cp[8] = 4'd0;

assign fuq_empty[9] = TRUE;
assign fuq_pRt[9] = 10'd0;
assign fuq_aRt[9] = 8'd0;
assign fuq_we[9] = 9'd0;
assign fuq_tag[9] = 8'd0;
assign fuq_res[9] = value_zero;
assign fuq_cp[9] = 4'd0;
*/
wire dram0_full, dram1_full;
/*
Qupls5_func_result_queue ufrq2
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[2]),
	.we_i(dram0_we & {9{dram0_oper.oper.v & dram0_oper.state==2'b11}}),
	.rse_i(dram0_rse),
	.tag_i(dram0_oper.oper.flags),
	.res_i(dram0_oper.oper.val),
	.we_o(fuq_we[2]),
	.pRt_o(fuq_pRt[2]),
	.aRt_o(fuq_aRt[2]),
	.tag_o(fuq_tag[2]),
	.res_o(fuq_res[2]),
	.cp_o(fuq_cp[2]),
	.empty(fuq_empty[2]),
	.full(dram0_full)
);
*/
/*
generate begin : gDRAM1q
	if (Qupls5_pkg::NDATA_PORTS > 1) begin
Qupls5_func_result_queue ufrq11
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[11]),
	.we_i(dram1_we & {9{dram1_oper.oper.v & dram1_oper.state==2'b11}}),
	.rse_i(dram1_rse),
	.tag_i(dram1_oper.oper.flags),
	.res_i(dram1_oper.oper.val),
	.we_o(fuq_we[11]),
	.pRt_o(fuq_pRt[11]),
	.aRt_o(fuq_aRt[11]),
	.tag_o(fuq_tag[11]),
	.res_o(fuq_res[11]),
	.cp_o(fuq_cp[11]),
	.empty(fuq_empty[11]),
	.full(dram1_full)
);
end
else begin
	assign fuq_we[11] = 9'd0;
	assign fuq_pRt[11] = 8'd0;
	assign fuq_aRt[11] = 7'd0;
	assign fuq_tag[11] = 8'b0;
	assign fuq_res[11] = 64'd0;
	assign fuq_cp[11] = 4'd0;
	assign fuq_empty[11] = 1'b1;
end
end
endgenerate
*/
// When doing floating-point we know the result will not be a capability, so
// the tag is simply defaulted to zero.
/*
generate begin : gFPU0q
	if (Qupls5_pkg::NFPU > 0) begin
Qupls5_func_result_queue ufrq8
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[6]),
	.we_i(fpu0_we),
	.rse_i(fpu0_rse2),
	.tag_i(8'd0),
	.res_i(fpu0_resA),
	.we_o(fuq_we[6]),
	.pRt_o(fuq_pRt[6]),
	.aRt_o(fuq_aRt[6]),
	.tag_o(fuq_tag[6]),
	.res_o(fuq_res[6]),
	.cp_o(fuq_cp[6]),
	.empty(fuq_empty[6]),
	.full(fpu0_full)
);
end
else begin
	assign fuq_we[6] = 9'd0;
	assign fuq_pRt[6] = 8'd0;
	assign fuq_aRt[6] = 7'd0;
	assign fuq_tag[6] = 8'b0;
	assign fuq_res[6] = 64'd0;
	assign fuq_cp[6] = 4'd0;
	assign fuq_empty[6] = 1'b1;
end
end
endgenerate
*/
/*
generate begin : gFPU1q
	if (Qupls5_pkg::NFPU > 1) begin
Qupls5_func_result_queue ufrq9
(
	.rst_i(rst),
	.clk_i(clk),
	.stomp_i(robentry_stomp),
	.rd_i(fuq_rd[7]),
	.we_i(fpu0_we),
	.rse_i(fpu0_rse2),
	.tag_i(8'd0),
	.res_i(fpu0_resA),
	.we_o(fuq_we[7]),
	.pRt_o(fuq_pRt[7]),
	.aRt_o(fuq_aRt[7]),
	.tag_o(fuq_tag[7]),
	.res_o(fuq_res[7]),
	.cp_o(fuq_cp[7]),
	.empty(fuq_empty[7]),
	.full(fpu0_full)
);
end
else begin
	assign fuq_we[7] = 9'd0;
	assign fuq_pRt[7] = 8'd0;
	assign fuq_aRt[7] = 7'd0;
	assign fuq_tag[7] = 8'b0;
	assign fuq_res[7] = 64'd0;
	assign fuq_cp[7] = 4'd0;
	assign fuq_empty[7] = 1'b1;
end
end
endgenerate
*/

// Mux the queue outputs onto the register file inputs.
generate begin : gWrPort
	for (g = 0; g < $size(wrport0_v); g = g + 1) begin
		if (NREG_WPORTS >= NFRQ) begin
			always_ff @(posedge clk) wrport0_v[g] <= ~fuq_empty[g];
			always_ff @(posedge clk) wrport0_we[g] <= fuq_we[g]; 
			always_ff @(posedge clk) wrport0_Rt[g] <= fuq_pRt[g]; 
			always_ff @(posedge clk) wrport0_aRt[g] <= fuq_aRt[g]; 
			always_ff @(posedge clk) wrport0_res[g] <= fuq_res[g]; 
			always_ff @(posedge clk) wrport0_cp[g] <= fuq_cp[g]; 
			always_ff @(posedge clk) wrport0_tag[g] <= fuq_tag[g]; 
			always_ff @(posedge clk) wrport0_rndx[g] <= fuq_rndx[g]; 
			/*
			always_ff @(posedge clk) wrport0_v[0] <= ~fuq_empty[0];
			always_ff @(posedge clk) wrport0_we[0] <= fuq_we[0]; 
			always_ff @(posedge clk) wrport0_Rt[0] <= fuq_pRt[0]; 
			always_ff @(posedge clk) wrport0_aRt[0] <= fuq_aRt[0]; 
			always_ff @(posedge clk) wrport0_res[0] <= fuq_res[0]; 
			always_ff @(posedge clk) wrport0_cp[0] <= fuq_cp[0]; 
			always_ff @(posedge clk) wrport0_tag[0] <= fuq_tag[0]; 

			always_ff @(posedge clk) wrport0_v[1] <= ~fuq_empty[1];
			always_ff @(posedge clk) wrport0_we[1] <= fuq_we[1]; 
			always_ff @(posedge clk) wrport0_Rt[1] <= fuq_pRt[1]; 
			always_ff @(posedge clk) wrport0_aRt[1] <= fuq_aRt[1]; 
			always_ff @(posedge clk) wrport0_res[1] <= fuq_res[1]; 
			always_ff @(posedge clk) wrport0_cp[1] <= fuq_cp[1]; 
			always_ff @(posedge clk) wrport0_tag[1] <= fuq_tag[1]; 

			always_ff @(posedge clk) wrport0_v[2] <= ~fuq_empty[2];
			always_ff @(posedge clk) wrport0_we[2] <= fuq_we[2]; 
			always_ff @(posedge clk) wrport0_Rt[2] <= fuq_pRt[2]; 
			always_ff @(posedge clk) wrport0_aRt[2] <= fuq_aRt[2]; 
			always_ff @(posedge clk) wrport0_res[2] <= fuq_res[2]; 
			always_ff @(posedge clk) wrport0_cp[2] <= fuq_cp[2]; 
			always_ff @(posedge clk) wrport0_tag[2] <= fuq_tag[2]; 

			always_ff @(posedge clk) wrport0_v[3] <= ~fuq_empty[4];
			always_ff @(posedge clk) wrport0_we[3] <= fuq_we[4]; 
			always_ff @(posedge clk) wrport0_Rt[3] <= fuq_pRt[4]; 
			always_ff @(posedge clk) wrport0_aRt[3] <= fuq_aRt[4]; 
			always_ff @(posedge clk) wrport0_res[3] <= fuq_res[4]; 
			always_ff @(posedge clk) wrport0_cp[3] <= fuq_cp[4]; 
			always_ff @(posedge clk) wrport0_tag[3] <= fuq_tag[4]; 
			*/
		end
		else begin
			always_ff @(posedge clk) wrport0_v[g] <= frq_upd[g]==5'd31 ? 1'b0 : ~fuq_empty[frq_upd[g]];
			always_ff @(posedge clk) wrport0_we[g] <= frq_upd[g]==5'd31 ? 9'b0 : fuq_we[frq_upd[g]]; 
			always_ff @(posedge clk) wrport0_Rt[g] <= frq_upd[g]==5'd31 ? 10'd0 : fuq_pRt[frq_upd[g]]; 
			always_ff @(posedge clk) wrport0_aRt[g] <= frq_upd[g]==5'd31 ? 8'd0 : fuq_aRt[frq_upd[g]]; 
			always_ff @(posedge clk) wrport0_res[g] <= frq_upd[g]==5'd31 ? value_zero : fuq_res[frq_upd[g]]; 
			always_ff @(posedge clk) wrport0_cp[g] <= frq_upd[g]==5'd31 ? 4'd0 : fuq_cp[frq_upd[g]]; 
			always_ff @(posedge clk) wrport0_tag[g] <= frq_upd[g]==5'd31 ? 8'd0 : fuq_tag[frq_upd[g]]; 
			always_ff @(posedge clk) wrport0_rndx[g] <= frq_upd[g]==5'd31 ? 8'd0 : fuq_rndx[frq_upd[g]]; 
		end
	end
end 
endgenerate

Qupls5_regfileMwNr #(.RPORTS(NREG_RPORTS), .WPORTS(NREG_WPORTS)) urf1 (
	.rst(rst),
	.clk(clk), 
	.wr(wrport0_v),
	.we(wrport0_we),
	.wa(wrport0_Rt),
	.i(wrport0_res),
	.ti(wrport0_tag),
	.ra(prnd),		// prn is one cycle ahead of prnv, so prnd is used.
	.rav(prnv),
	.o(rfo),
	.to(rfo_flags),
	.rao(rf_rego),
	.ravo(rf_regvo)
);

generate begin : gCapRegfile
	if (SUPPORT_CAPABILITIES)
Qupls5_cap_regfile #(.RPORTS(NREG_RPORTS), .WPORTS(1)) ucaprf1 (
	.rst(rst),
	.clk(clk), 
	.wr(~cap_fuq_empty),
	.we(cap_fuq_we),
	.wa(cap_fuq_pRt),
	.i(cap_fuq_res),
	.ti(cap_fuq_tag),
	.ra(prnd),
	.rav(prnv),
	.o(cap_rfo),
	.to(cap_rfo_flags),
	.rao(cap_rf_rego),
	.ravo(cap_rf_regvo)
);
else begin
	assign cap_rfo = 'd0;
	assign cap_rfo_flags = 'd0;
	assign cap_rf_rego = 'd0;
	assign cap_rf_regvo = 'd0;
end
end
endgenerate

always_ff @(posedge clk)
begin
	for (n44 = 0; n44 < NREG_WPORTS; n44 = n44 + 1)
		$display("wr%d:%d Rt=%d/%d res=%x",// sc_done=%d Rtz2=%d",
			n44[2:0], wrport0_v[n44], wrport0_aRt[n44], wrport0_Rt[n44], wrport0_res[n44]);//, sau0_sc_done2[n44], sau0_aRdv2[n44]);
end

// Build a list of registers that need to be read.
// We look for needed registers from the ROB where the instruction has been
// dispatched already (out!=0) and it is a valid non-stomped on instruction.
Qupls5_pkg::rob_bitmask_t lfa2;
always_comb
begin
	lfa2 = 64'd0;
	foreach (lfa[n68])
		lfa2 |= lfa[n68];
end

always_comb
begin
	n64 = 0;
	foreach(rrl[n63]) begin
		rrl[n63].rndx = 6'd63;
		rrl[n63].ondx = 3'd7;
		rrl[n63].regno = 6'd63;
	end
	foreach (rob[n63]) begin
		if (rob[n63].v && !rob[n63].stomped && &rob[n63].out && lfa2[n63] && ~|rob[n63].cmt) begin
			if (n64 < 12 && !rob[n63].argA_v) begin
				rrl[n64].rndx = n63;
				rrl[n64].ondx = 3'd0;
				rrl[n64].regno = rob[n63].op.pRs1;
				n64 = n64 + 1;
			end
			if (n64 < 12 && !rob[n63].argB_v) begin
				rrl[n64].rndx = n63;
				rrl[n64].ondx = 3'd1;
				rrl[n64].regno = rob[n63].op.pRs2;
				n64 = n64 + 1;
			end
			if (n64 < 12 && !rob[n63].argC_v) begin
				rrl[n64].rndx = n63;
				rrl[n64].ondx = 3'd2;
				rrl[n64].regno = rob[n63].op.pRs3;
				n64 = n64 + 1;
			end
			if (n64 < 12 && !rob[n63].argD_v) begin
				rrl[n64].rndx = n63;
				rrl[n64].ondx = 3'd3;
				rrl[n64].regno = rob[n63].op.pRs4;
				n64 = n64 + 1;
			end
			if (n64 < 12 && !rob[n63].argT_v) begin
				rrl[n64].rndx = n63;
				rrl[n64].ondx = 3'd4;
				rrl[n64].regno = rob[n63].op.pRd;
				n64 = n64 + 1;
			end
			if (n64 < 12 && !rob[n63].argDRM_v) begin
				rrl[n64].rndx = n63;
				rrl[n64].ondx = 3'd5;
				rrl[n64].regno = rob[n63].op.pDRM;
				n64 = n64 + 1;
			end
			/*
			// Here, all the operands were marked valid in the ROB, yet the RS is still
			// looking for one. Try picking them for lookup.
			if (rrl[n64].ondx==3'd7) begin
				foreach(lfa2[n70]) begin
					rrl[n64].rndx = n70;
					rrl[n64].ondx = 3'd0;	// argA
					rrl[n64].regno = rob[n63].op.pRs1;
					n64 = n64 + 1;
					if (n64 < 12) begin
						rrl[n64].rndx = n70;
						rrl[n64].ondx = 3'd1;	// argB
						rrl[n64].regno = rob[n63].op.pRs2;
						n64 = n64 + 1;
					end
					if (n64 < 12) begin
						rrl[n64].rndx = n70;
						rrl[n64].ondx = 3'd2;	// argC
						rrl[n64].regno = rob[n63].op.pRs3;
						n64 = n64 + 1;
					end
					if (n64 < 12) begin
						rrl[n64].rndx = n70;
						rrl[n64].ondx = 3'd3;	// argD
						rrl[n64].regno = rob[n63].op.pRs4;
						n64 = n64 + 1;
					end
					if (n64 < 12) begin
						rrl[n64].rndx = n70;
						rrl[n64].ondx = 3'd4;
						rrl[n64].regno = rob[n63].op.pRd;
						n64 = n64 + 1;
					end
					if (n64 < 12) begin
						rrl[n64].rndx = n70;
						rrl[n64].ondx = 3'd5;
						rrl[n64].regno = rob[n63].op.pDRM;
						n64 = n64 + 1;
					end
				end
			end
			*/
		end
	end
end

Qupls5_copydst #(.PERFORMANCE(PERFORMANCE)) ucpydst1
(
	.rst(rst),
	.clk(clk),
	.rob(rob),
	.fcu_branch_resolved(fcu_branch_resolved),
	.fcu_idv(fcu_rser.v),
	.fcu_id(fcu_rser.rndx),
	.skip_list(fcu_skip_list),
	.takb(takb),
	.stomp(robentry_stomp),
	.unavail_list(unavail_list),
	.copydst(robentry_cpydst)
);

// Calc the location of the ROB tail pointer after a stomp.
Qupls5_stail ustail1
(
	.head0(head[0]),
	.tail0(tails[0]),
	.robentry_stomp(robentry_stomp),
	.rob(rob),
	.stail(stail)
);

pc_address_t tpc;
always_comb
	tpc = fcu_pc + 4'd4;

// The branchmiss_pc works when the branch has been resolved. Mark the
// appropriate stream live.
Qupls5_branchmiss_pc_qp5 umisspc1
(
	.rst(rst),
	.clk(clk),
	.rse(fcu_rser),
	.pc_stack(pc_stack),
	.current_pc(pc),
	.takb(takb),
	.misspc(fcu_misspc1),
	.icdp(icdp),
	.icdp_chk(icdp_chk),
	.smij_vec(vec_dat),
	.vector(irq_in.vector),
	.syscall_vector(syscall_vectors),
	.kernel_vector(kernel_vectors),
	.missgrp(fcu_missgrp),
	.live_stream(live_stream),
	.clr_live_stream(alloc_stream)
);

always_comb
	fcu_missir <= fcu_instr;

wire cd_fcu_id;
reg takbr1;
reg takbr;
always_ff @(posedge clk) takbr1 <= takb;
always_ff @(posedge clk) if (fcu_new) takbr <= takb;
always_ff @(posedge clk) fcu_rser <= fcu_rse;

always_comb
begin
	fcu_exc = Qupls5_pkg::FLT_NONE;
	// ToDo: fix check
	if (fcu_rse.uop.opcode==Qupls5_pkg::OP_CHK) begin
//		fcu_exc = cause_code_t'(fcu_instr.ins[34:27]);
		fcu_exc = Qupls5_pkg::FLT_NONE;
	end
end

// Conditional branches are the only ones detected here.
reg branchmiss_det,branchmiss_det2;
always_comb
	branchmiss_det = ((takb && !fcu_rser.bt) || (!takb && fcu_rser.bt)) && fcu_rser.v;
always_ff @(posedge clk)
	branchmiss_det2 <= branchmiss_det;

// Branchmiss flag

Qupls5_branchmiss_flag ubmf1
(
	.rse(fcu_rser),
	.miss_det(branchmiss_det),
	.miss_flag(fcu_branchmiss)
);

Qupls5_backout_flag ubkoutf1
(
	.rst(rst),
	.clk(clk),
	.fcu_branch_resolved(fcu_branch_resolved),
	.fcu_rse(fcu_rser),
	.takb(takb),
	.fcu_found_destination(fcu_found_destination),
	.backout(backout)
);

// The restore flag was missed in SIM, maybe because of timing. So the
// inputs have been extended to cross two clock cycle. It is critical
// that the restore flag does not get missed.

Qupls5_restore_flag urstf1
(
	.rst(rst),
	.clk(clk),
	.fcu_branch_resolved(branch_resolved|branch_resolved2),
	.rse(fcu_rse|fcu_rser),
	.fcu_found_destination(fcu_found_destination),
	.branchmiss_det(branchmiss_det|branchmiss_det2),
	.restore(restore)
);

// Registering the branch miss signals may allow a second miss directly after
// the first one to occur. We want to process only the first miss. Three in
// a row cannot happen as the stomp signal is active by then.

reg brtgtvr;
always_comb
	branchmiss = rst ? FALSE: (excmiss | fcu_branchmiss);// & ~branchmiss;

reg ap2;
always_ff @(posedge clk)
	ap2 <= advance_pipeline;
	
always_ff @(posedge clk)
if (rst)
	branchmissd <= FALSE;
else begin
	case(1'b1)
	excmiss: branchmissd <= TRUE;
	fcu_branchmiss: branchmissd <= TRUE;
	ap2: branchmissd <= FALSE;
	endcase
end

always_ff @(posedge clk)
	missid <= rst ? 8'd0 : excmiss ? excid : fcu_rse.rndx;
always_ff @(posedge clk)
	missid_v <= rst ? 1'b0 : excmiss ? VAL : fcu_rse.v;


always_ff @(posedge clk)
if (rst) begin
	misspc <= {$bits(Qupls5_pkg::pc_address_ex_t){1'b0}};
	misspc.stream.stream = 5'd1;
end
else begin
	if (branchmiss|branchmissd) begin
		case(1'b1)
		excmiss: misspc <= excmisspc;
		default:	misspc <= fcu_misspc1;
		endcase
		$display("Qupls5: fcu_misspc=%h",fcu_misspc1);
		// For now, until stream is fixed.
		misspc.stream.stream <= 5'd1;
	end
end

/*
always_ff @(posedge clk)
if (rst)
	missir <= {26'd0,Qupls5_pkg::OP_NOP};
else begin
//	if (advance_pipeline)
	if (branch_state==Qupls5_pkg::BS_CHKPT_RESTORE)
		missir <= excmiss ? excir : fcu_missir;
end
*/
/*
wire s4s7 = (pc.pc==misspc.pc && ihito && brtgtvr) ||
	(robentry_stomp[fcu_rse.rndx] || (rob[fcu_rse.rndx].out[1] && !rob[fcu_rse.rndx].v))
	;
*/
/*
wire s5s7 = (next_pc.pc==misspc.pc && ihit && (rob[fcu_rse.rndx].done==2'b11 || fcu_idle)) ||
//wire s5s7 = (next_pc==misspc && get_next_pc && ihito && (rob[fcu_rse.rndx].done==2'b11 || fcu_idle)) ||
	(robentry_stomp[fcu_rse.rndx] || 
	(!rob[fcu_rse.rndx].v))
//	(rob[fcu_rse.rndx].out[1] && !rob[fcu_rse.rndx].v))
	;
*/
/*
always_ff @(posedge clk)
if (rst)
	branch_state <= Qupls5_pkg::BS_IDLE;
else begin
//		if (fcu_rndxv && fcu_idle && branch_state==BS_IDLE)
//			branch_state <= 3'd0;
	if (TRUE) begin
		case(branch_state)
		Qupls5_pkg::BS_IDLE:
			if (branchmiss)
				branch_state <= Qupls5_pkg::BS_CHKPT_RESTORE;
		Qupls5_pkg::BS_CHKPT_RESTORE:
			branch_state <= Qupls5_pkg::BS_CHKPT_RESTORED;
		Qupls5_pkg::BS_CHKPT_RESTORED:
		// if (restored)
			branch_state <= Qupls5_pkg::BS_STATE3;
		Qupls5_pkg::BS_STATE3:
			branch_state <= Qupls5_pkg::BS_CAPTURE_MISSPC;
		Qupls5_pkg::BS_CAPTURE_MISSPC:
//			if (s4s7)
//				branch_state <= BS_DONE2;
//			else
				branch_state <= Qupls5_pkg::BS_DONE;
		Qupls5_pkg::BS_DONE:
			if (s5s7)
				branch_state <= Qupls5_pkg::BS_DONE2;
		Qupls5_pkg::BS_DONE2:
			branch_state <= Qupls5_pkg::BS_IDLE;
		default:
			branch_state <= Qupls5_pkg::BS_IDLE;
		endcase
	end
end
*/
/*
always_ff @(posedge clk)
if (rst)
	bs_idle_oh <= TRUE;
else begin
	case(branch_state)
	Qupls5_pkg::BS_IDLE:
		if (branchmiss)
			bs_idle_oh <= FALSE;
	Qupls5_pkg::BS_DONE2:
		bs_idle_oh <= TRUE;
	default:	
		bs_idle_oh <= TRUE;
	endcase
end

always_ff @(posedge clk)
if (rst)
	bs_done_oh <= FALSE;
else begin
	case(branch_state)
	Qupls5_pkg::BS_CAPTURE_MISSPC:
		bs_done_oh <= TRUE;
	Qupls5_pkg::BS_DONE:
		if (s5s7)
			bs_done_oh <= FALSE;
	default:	;
	endcase
end
*/

// ----------------------------------------------------------------------------
// Predicate numbers
// ----------------------------------------------------------------------------
/*
ffz48 uffzprd0 (.i({16'hFFFF,pred_alloc_map}), .o(pred_no[0]));
ffz48 uffzprd1 (.i({16'hFFFF,pred_alloc_map} | (48'd1 << pred_no[0])), .o(pred_no[1]));
ffz48 uffzprd2 (.i({16'hFFFF,pred_alloc_map} | (48'd1 << pred_no[0])| (48'd1 << pred_no[1])), .o(pred_no[2]));
ffz48 uffzprd3 (.i({16'hFFFF,pred_alloc_map} | (48'd1 << pred_no[0])| (48'd1 << pred_no[1])| (48'd1 << pred_no[2])), .o(pred_no[3]));
*/
// ----------------------------------------------------------------------------
// ISSUE stage combo logic
// ----------------------------------------------------------------------------

rob_ndx_t sau0_rndx;
rob_ndx_t sau1_rndx;
rob_ndx_t fpu0_rndx; 
rob_ndx_t fpu1_rndx; 
Qupls5_pkg::lsq_ndx_t mem0_lsndx, mem1_lsndx;
Qupls5_pkg::beb_ndx_t beb_ndx;
wire mem0_lsndxv, mem1_lsndxv;
reg fpu0_rndxv, fpu1_rndxv, fcu_rndxv;
reg sau0_rndxv, sau1_rndxv;
reg agen0_rndxv, agen1_rndxv;
Qupls5_pkg::rob_bitmask_t rob_memissue;
wire [3:0] beb_issue;
wire ratv0_rndxv;
wire ratv1_rndxv;
wire ratv2_rndxv;
wire ratv3_rndxv;
rob_ndx_t ratv0_rndx;
rob_ndx_t ratv1_rndx;
rob_ndx_t ratv2_rndx;
rob_ndx_t ratv3_rndx;

// Convenience names
// ToDo: fix these duplicates
wire agen0_idle = tlb0_v|~agen0_rse.v;
wire agen1_idle = tlb1_v|~agen1_rse.v;
always_comb
	agen0_id = agen0_rse.rndx;
always_comb
	agen0_idv = agen0_rse.v;
always_comb
	agen0_rndx = agen0_rse.rndx;
always_comb
	agen0_rndxv = agen0_rse.v;
always_comb
	agen1_id = agen1_rse.rndx;
always_comb
	agen1_idv = agen1_rse.v;
always_comb
	agen1_v = agen1_rse.v;
always_comb
	sau0_id = xpipe_rse[0].rndx;
always_comb
	sau0_rndx = xpipe_rse[0].rndx;
always_comb
	sau0_rndxv = xpipe_rse[0].v;
always_comb
	sau1_id = xpipe_rse[1].rndx;
always_comb
	sau1_rndx = xpipe_rse[1].rndx;
always_comb
	sau1_rndxv = xpipe_rse[1].v;
always_comb
	fpu0_id = fpu0_rse.rndx;
always_comb
	fpu1_id = fpu1_rse.rndx;
	
Qupls5_pkg::rob_bitmask_t cpu_request_cancel;
Qupls5_pkg::rob_bitmask_t mem_dispatchable;

Qupls5_mem_sched umems1
(
	.rst(rst),
	.clk(clk),
	.dram0_avail(dram0==DRAMSLOT_AVAIL),
	.dram1_avail(dram1==DRAMSLOT_AVAIL),
	.lsq_head(lsq_head),
	.cancel(cpu_request_cancel),
	.seq_consistency(1'b1),
	.robentry_stomp(robentry_stomp),
	.rob(rob),
	.lsq(lsq),
	.memissue(rob_memissue),
	.mem_dispatchable(mem_dispatchable),	
	.ndx0(mem0_lsndx),
	.ndx1(mem1_lsndx),
	.ndx0v(mem0_lsndxv),
	.ndx1v(mem1_lsndxv)
);

// Out-of-order dispatch takes input from the ROB and dispatches to the 
// reservation stations.
Qupls5_instruction_dispatcher #(.MWIDTH(MWIDTH), .DISPATCH_COUNT(DISPATCH_WIDTH)) uid1
(
	.rst(rst),
	.clk(clk),
	.stomp(robentry_stomp),
	.pgh(pgh),
	.head(head),
	.rob(rob),
	.rse_busy(rs_busy),
	.rse_o(rse),
	.rob_dispatched_o(rob_dispatched),
	.rob_unimplemented_o(rob_unimplemented)
);
assign stall_dsp = FALSE;

generate begin : gCapDispatcher
	if (SUPPORT_CAPABILITIES) begin
Qupls5_cap_instruction_dispatcher #(.MWIDTH(MWIDTH), .DISPATCH_COUNT(1)) uid1
(
	.rst(rst),
	.clk(clk),
	.stomp(robentry_stomp),
	.pgh(pgh),
	.rob(rob),
	.busy(rs_busy),
	.rse_o(cap_rse),
	.rob_dispatched_o(rob_cap_dispatched),
	.rob_unimplemented_o()
);
	end
end
endgenerate

/*
generate begin : gDispatcher
	if (DISPATCH_STRATEGY==0) begin
// In-order dispatch takes input from the pipeline and dispatches to the
// reservations stations.
Qupls5_pipeline_dsp #(.MWIDTH(MWIDTH), .DISPATCH_COUNT(DISPATCH_WIDTH))
udps1
(
	.rst(rst),
	.clk(clk),
	.ce(1'b1),//advance_pipeline), stall_dsp causes a timing loop
	.stomp(robentry_stomp),
	.tail(tails),
	.pg_ren(pg_ren),
	.pg_dsp(pg_dsp),		// not used
	.stall_dsp(stall_dsp),
	.busy(rs_busy),
	.rse_o(rse),
	.rob_dispatched_o(rob_dispatched),
	.rob_dispatched_v_o()
);
end
end
endgenerate
*/
/*
assign aRs[0] = rob[sau0_rndx].op.decbus.Rs1;
assign aRs[7] = rob[sau0_rndx].op.decbus.Rs2;
assign aRs[3] = rob[sau0_rndx].op.decbus.Rs3;
assign aRs[4] = rob[sau0_rndx].op.decbus.Rd;

assign aRs[1] = rob[sau1_rndx].op.decbus.Rs1;
assign aRs[8] = rob[sau1_rndx].op.decbus.Rs2;
assign aRs[9] = rob[sau1_rndx].op.decbus.Rs3;
assign aRs[10] = rob[sau1_rndx].op.decbus.Rd;

assign aRs[2] = rob[fpu0_rndx].op.decbus.Rs1;
assign aRs[11] = rob[fpu0_rndx].op.decbus.Rs2;
assign aRs[12] = rob[fpu0_rndx].op.decbus.Rs3;
assign aRs[13] = rob[fpu0_rndx].op.decbus.Rd;

assign aRs[3] = rob[fpu1_rndx].op.decbus.Rs1;
assign aRs[14] = rob[fpu1_rndx].op.decbus.Rs2;
assign aRs[15] = rob[fpu1_rndx].op.decbus.Rs3;
assign aRs[16] = rob[fpu1_rndx].op.decbus.Rd;

assign aRs[4] = rob[fcu_rndx].op.decbus.Rs1;
assign aRs[17] = rob[fcu_rndx].op.decbus.Rs2;

assign aRs[5] = rob[agen0_rndx].op.decbus.Rs1;
assign aRs[18] = rob[agen0_rndx].op.decbus.Rs2;
assign aRs[19] = rob[agen0_rndx].op.decbus.Rs3;
assign aRs[20] = rob[agen0_rndx].op.decbus.Rd;

assign aRs[6] = rob[agen1_rndx].op.decbus.Rs1;
assign aRs[21] = rob[agen1_rndx].op.decbus.Rs2;
assign aRs[22] = rob[agen1_rndx].op.decbus.Rs3;
assign aRs[23] = rob[agen1_rndx].op.decbus.Rd;

assign aRs[26] = 8'd0;
assign aRs[27] = 8'd0;
assign aRs[28] = 8'd0;
assign aRs[29] = 8'd0;
assign aRs[30] = 8'd0;
assign aRs[31] = 8'd0;
*/

// ----------------------------------------------------------------------------
// EXECUTE stage combo logic
// ----------------------------------------------------------------------------

value_t csr_res0, csr_res1;
reg [255:0] csr_res6;
cpu_types_pkg::flags_t csr_res_flags6;
wire div_dbz;

generate begin : gReadCsr
begin
	if (SUPPORT_XPIPE0 && SUPPORT_CSR0)
		always_comb
			tReadCSR(csr_res0,xpipe_rse[0].argI[15:0]);
	else
		assign csr_res0 = value_zero;
	if (SUPPORT_XPIPE1 && SUPPORT_CSR1)
		always_comb
			tReadCSR(csr_res1,xpipe_rse[1].argI[15:0]);
	else
		assign csr_res1 = value_zero;
	if (SUPPORT_XPIPE6)
		always_comb
			tReadCapCSR(csr_res6,csr_res_flags6,cap_xpipe_rse.argI[15:0]);
	else begin
		assign csr_res_flags6 = 8'h00;
		assign csr_res6 = 256'd0;
	end
end
end
endgenerate

always_comb
	if (!((SUPPORT_XPIPE0 && SUPPORT_CSR0) || (SUPPORT_XPIPE1 && SUPPORT_CSR1)))
		$display("Qupls5 Warning: no CSR access supported.");

generate begin : gExPipe0
	if (SUPPORT_XPIPE0)
Qupls5_expipe01 #(.PIPE(3'd0)) uxpipe0
(
	.rst(rst),
	.clk(clk),
	.clk3x(clk2x),
	.idle(),
	.stomp(robentry_stomp),
	.rse_i(xpipe_rse[0]),
	.rse_o(xpipe_rseo[0]),
	.rm(),
	.z(sau0_predz),
	.cptgt(xpipe0_cptgt),
	.o(xpipe_res[0]),
	.flags_o(xpipe_flags[0]),
	.csr(csr_res0),
	.cpl(cr0.pl),
	.sto(),
	.ust(),
	.otag(),
	.we_o(xpipe0_we),
	.exc(xpipe0_exc),
	.tlb_v(1'b0),
	.adr(),
	.adrv(),
	.agen_rse(),
	.fcu_rse(fcu_rse0),
	.cr0(cr0),
	.ic_irq(ic_irq),	
	.irq_sn(irq_sn),
	.takb(takb0),
	.fcu_adr(fcu_res0)
);
else begin
	assign xpipe_flags[0] = 8'h00;
	assign xpipe_rseo[0] = {$bits(reservation_station_entry_t){1'b0}};
	assign xpipe0_we = 9'd0;
	assign xpipe_res[0] = 64'd0;
	assign fcu_rse0 = {$bits(reservation_station_entry_t){1'b0}};
	assign fcu_res0 = 64'd0;
	assign takb0 = 1'b0;
end
end
endgenerate

generate begin : gExPipe1
	if (SUPPORT_XPIPE1)
Qupls5_expipe01 #(.PIPE(3'd1)) uxpipe1
(
	.rst(rst),
	.clk(clk),
	.clk3x(clk2x),
	.idle(),
	.stomp(robentry_stomp),
	.rse_i(xpipe_rse[1]),
	.rse_o(xpipe_rseo[1]),
	.rm(),
	.z(sau1_predz),
	.cptgt(xpipe1_cptgt),
	.o(xpipe_res[1]),
	.flags_o(xpipe_flags[1]),
	.csr(csr_res1),
	.cpl(cr0.pl),
	.sto(),
	.ust(),
	.otag(),
	.we_o(xpipe1_we),
	.exc(xpipe1_exc),
	.tlb_v(1'b0),
	.adr(),
	.adrv(),
	.agen_rse(),
	.fcu_rse(fcu_rse1),
	.cr0(cr0),
	.ic_irq(ic_irq),	
	.irq_sn(irq_sn),
	.takb(takb1),
	.fcu_adr(fcu_res1)
);
else begin
	assign xpipe_flags[1] = 8'h00;
	assign xpipe_rseo[1] = {$bits(reservation_station_entry_t){1'b0}};
	assign xpipe1_we = 9'd0;
	assign xpipe_res[1] = 64'd0;
	assign fcu_rse1 = {$bits(reservation_station_entry_t){1'b0}};
	assign fcu_res1 = 64'd0;
	assign takb1 = 1'b0;
end
end
endgenerate

assign fcu_rse = fcu_rse0|fcu_rse1;
assign fcu_res = fcu_res0|fcu_res1;	// <- dead variables here I think
assign takb = takb0|takb1;

generate begin : gExPipe2
	if (SUPPORT_XPIPE2)
Qupls5_expipe23_qp5 #(.PIPE(3'd2)) uxpipe2
(
	.rst(rst),
	.clk(clk),
	.clk3x(clk2x),
	.idle(),
	.stomp(robentry_stomp),
	.rse_i(xpipe_rse[2]),
	.rse_o(xpipe_rseo[2]),
	.rm(),
	.z(),
	.cptgt(xpipe2_cptgt),
	.o(xpipe_res[2]),
	.flags_o(xpipe_flags[2]),
	.sto(),
	.ust(),
	.otag(),
	.we_o(xpipe2_we),
	.exc(xpipe2_exc),
	.tlb_v(1'b0),
	.adr(),
	.adrv(),
	.agen_rse()
);
else begin
	assign xpipe_flags[2] = 8'h00;
	assign xpipe_rseo[2] = {$bits(reservation_station_entry_t){1'b0}};
	assign xpipe2_we = 9'd0;
	assign xpipe_res[2] = 64'd0;
end
end
endgenerate

generate begin : gExPipe3
	if (SUPPORT_XPIPE3)
Qupls5_expipe23_qp5 #(.PIPE(3'd3)) uxpipe3
(
	.rst(rst),
	.clk(clk),
	.clk3x(clk2x),
	.idle(),
	.stomp(robentry_stomp),
	.rse_i(xpipe_rse[3]),
	.rse_o(xpipe_rseo[3]),
	.rm(),
	.z(),
	.cptgt(xpipe3_cptgt),
	.o(xpipe_res[3]),
	.flags_o(xpipe_flags[3]),
	.sto(),
	.ust(),
	.otag(),
	.we_o(xpipe3_we),
	.exc(xpipe3_exc),
	.tlb_v(1'b0),
	.adr(),
	.adrv(),
	.agen_rse()
);
else begin
	assign xpipe_flags[3] = 8'h00;
	assign xpipe_rseo[3] = {$bits(reservation_station_entry_t){1'b0}};
	assign xpipe3_we = 9'd0;
	assign xpipe_res[3] = 64'd0;
end
end
endgenerate

always_comb
	for (n69 = 0; n69 < ROB_ENTRIES; n69 = n69 + 1)
		robentry_done[n69] = &rob[n69].done;

generate begin : gExPipe4
	if (SUPPORT_XPIPE4)
Qupls5_expipe45_qp5 #(.PIPE(3'd4)) uxpipe4
(
	.rst(rst),
	.clk(clk),
	.clk3x(clk2x),
	.idle(),
	.stall(xpipe4_stall),
	.stomp(robentry_stomp),
	.rse_i(xpipe_rse[4]),
	.rse_o(xpipe_rseo[4]),
	.rm(),
	.ddc(ddc),
	.z(),
	.cptgt(xpipe4_cptgt),
	.o(xpipe_res[4]),
	.flags_o(xpipe_flags[4]),
	.sto(),
	.ust(),
	.otag(),
	.we_o(xpipe4_we),
	.done(xpipe4_done),
	.exc(xpipe4_exc),
	.tlb_v(tlb0_v),
	.adr(agen0_adr),
	.adrv(agen0_adrv),
	.agen_v(agen0_v),
	.agen_rse(agen0_rse),
	.mem_rse_i(dram0_rse),
	.mem_res_i(dram0_oper.oper.val),
	.mem_flags_i(dram0_oper.oper.flags),
	.mem_stomp_i(dram0_stomp),
	.rob_done(robentry_done)
);
else begin
	assign xpipe_flags[4] = 8'h00;
	assign xpipe_rseo[4] = {$bits(reservation_station_entry_t){1'b0}};
	assign xpipe4_we = 9'd0;
	assign xpipe_res[4] = 64'd0;
	assign agen0_adr = 64'd0;
	assign agen0_adrv = INV;
	assign agen0_rse = {$bits(reservation_station_entry_t){1'b0}};
end
end
endgenerate

generate begin : gExPipe5
	if (SUPPORT_XPIPE5)
Qupls5_expipe45_qp5 #(.PIPE(3'd5)) uxpipe5
(
	.rst(rst),
	.clk(clk),
	.clk3x(clk2x),
	.idle(),
	.stall(xpipe5_stall),
	.stomp(robentry_stomp),
	.rse_i(xpipe_rse[5]),
	.rse_o(xpipe_rseo[5]),
	.rm(),
	.ddc(ddc),
	.z(),
	.cptgt(xpipe5_cptgt),
	.o(xpipe_res[5]),
	.flags_o(xpipe_flags[5]),
	.sto(),
	.ust(),
	.otag(),
	.we_o(xpipe5_we),
	.done(xpipe5_done),
	.exc(xpipe5_exc),
	.tlb_v(tlb1_v),
	.adr(agen1_adr),
	.adrv(agen1_adrv),
	.agen_rse(agen1_rse),
	.mem_rse_i(dram1_rse),
	.mem_res_i(dram1_oper.oper.val),
	.mem_flags_i(dram1_oper.oper.flags),
	.mem_stomp_i(dram1_stomp),
	.rob_done(robentry_done)
);
else begin
	assign xpipe_flags[5] = 8'h00;
	assign xpipe_rseo[5] = {$bits(reservation_station_entry_t){1'b0}};
	assign xpipe5_we = 9'd0;
	assign xpipe_res[5] = 64'd0;
	assign agen1_adr = 64'd0;
	assign agen1_adrv = INV;
	assign agen1_rse = {$bits(reservation_station_entry_t){1'b0}};
end
end
endgenerate

generate begin : gExPipe6
	if (SUPPORT_XPIPE6)
Qupls5_expipe6 #(.PIPE(3'd6)) uxpipe6
(
	.rst(rst),
	.clk(clk),
	.clk3x(clk2x),
	.idle(),
	.stomp(robentry_stomp),
	.rse_i(cap_xpipe_rse),
	.rse_o(cap_xpipe_rseo),
	.rm(),
	.ddc(ddc),
	.z(),
	.cptgt(xpipe5_cptgt),
	.o(cap_xpipe_res),
	.o_flags(cap_xpipe_res_flags),
	.csr(csr_res6),
	.csr_flags(csr_res_flags6),
	.sto(),
	.ust(),
	.otag(),
	.we_o(xpipe5_we),
	.done(xpipe5_done),
	.exc(xpipe5_exc)
);
else begin
	assign cap_xpipe_rseo = {$bits(cap_reservation_station_entry_t){1'b0}};
	assign xpipe6_we = 33'd0;
	assign cap_xpipe_res = 256'd0;
end
end
endgenerate

/*
Qupls5_meta_alu #(.SAU0(1'b1)) ualu0
(
	.rst(rst),
	.clk(clk),
	.rse_i(xpipe_rse[0]),
	.rse_o(xpipe_rseo[0]),
	.cptgt(sau0_cptgt),
	.z(sau0_predz),
	.stomp(robentry_stomp),
	.csr(csr_res),
	.canary(canary),
	.cpl(cr0.pl),
	.qres(fpu0_resH),
	.o(xpipe_res[0]),
	.we_o(xpipe0_we),
	.exc(xpipe0_exc),
	.fcu_rse_o(),
	.cr0(64'd0),
	.ic_irq(6'd0),	
	.irq_sn(8'h00),
	.takb(),
	.adr()
);
*/
/*
generate begin : gIMul
if (Qupls5_pkg::SUPPORT_IMUL)
	Qupls5_meta_imul uimul0
	(
		.rst(rst),
		.clk(clk),
		.stomp(robentry_stomp),
		.rse_i(imul0_rse),
		.rse_o(imul0_rse2),
		.lane(3'd0),
		.cptgt(imul0_cptgt),
		.z(imul0_predz),
		.o(imul0_res),
		.we_o(imul0_we),
		.mul_done()
	);
else begin
	assign imul0_res2 = {$bits(reservation_station_entry_t){1'b0}};
	assign imul0_we = FALSE;
	assign imul0_res = value_zero;
end
end
endgenerate
*/
wire idiv0_dbz;
wire [63:0] div0_exc;
/*
generate begin : gIDiv
if (Qupls5_pkg::SUPPORT_IDIV)
Qupls5_meta_idiv uidiv0
(
	.rst(rst),
	.clk(clk),
	.clk2x(clk2x),
	.ld(idiv0_ld),
	.rse_i(idiv0_rse),
	.rse_o(idiv0_rse2),
	.cptgt(idiv0_cptgt),
	.z(idiv0_predz),
	.o(idiv0_res),
	.we_o(idiv0_we),
	.div_done(idiv0_done),
	.div_dbz(idiv0_dbz),
	.exc(div0_exc),
	.q_rst(q_rst),
	.q_trigger(q_trigger),
	.q_rd(q_rd),
	.q_wr(q_wr),
	.q_addr(q_addr),
	.q_rd_data(q_rd_data),
	.q_wr_data(q_wr_data)
);
else begin
	assign idiv0_done = TRUE;
	assign idiv0_dbz = FALSE;
	assign idiv0_res = value_zero;
	assign q_rst = 16'd0;
	assign q_trigger = 16'd0;
	assign q_rd = 16'd0;
	assign q_wr = 16'd0;
	assign q_addr = 16'd0;
	assign q_wr_data = 64'd0;
end
end
endgenerate
*/
/*
generate begin : gALU1
if (Qupls5_pkg::NSAU > 1) begin
	Qupls5_meta_alu #(.SAU0(1'b0),.SAU1(1'b1)) ualu1
	(
		.rst(rst),
		.clk(clk),
		.rse_i(xpipe_rse[1]),
		.rse_o(xpipe_rseo[1]),
		.cptgt(sau1_cptgt),
		.z(sau1_predz),
		.stomp(robentry_stomp),
		.csr(14'd0),
		.canary(canary),
		.cpl(cr0.pl),
		.qres(64'd0),
		.o(xpipe_res[1]),
		.we_o(xpipe1_we),
		.exc(xpipe1_exc),
		.fcu_rse_o(fcu_rse),
		.cr0(cr0),
		.ic_irq(ic_irq),	
		.irq_sn(irq_sn),
		.takb(takb),
		.adr(fcu_res)
	);
end
end
endgenerate
*/
//assign sau0_out = sau0_dataready;
//assign sau1_out = sau1_dataready;

//assign  fcu_state1 = fcu_dataready;
/*
generate begin : gFMA
if (Qupls5_pkg::NFMA > 0) begin
	Qupls5_meta_fma umfma1
	(
		.rst(rst),
		.clk(clk),
		.idle(),
		.stomp(robentry_stomp),
		.rse_i(fma0_rse),
		.rse_o(fma0_rse2),
		.z(1'b0),
		.cptgt(8'h00),
		.o(fma0_res),
		.otag(),
		.we_o(fma0_we),
		.done(),
		.exc()
	);
end
else begin
	always_comb
	begin
		fma0_rse2 = {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};
		fma0_res = value_zero;
	end
end

if (Qupls5_pkg::NFMA > 1) begin
	Qupls5_meta_fma umfma2
	(
		.rst(rst),
		.clk(clk),
		.idle(),
		.stomp(robentry_stomp),
		.rse_i(fma1_rse),
		.rse_o(fma1_rse2),
		.z(1'b0),
		.cptgt(8'h00),
		.o(fma1_res),
		.otag(),
		.we_o(fma1_we),
		.done(),
		.exc()
	);
end
else begin
	always_comb
	begin
		fma1_rse2 = {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};
		fma1_res = value_zero;
	end
end
end
endgenerate
*/
// ToDo: add result exception 
/*
generate begin : gFpu
if (Qupls5_pkg::NFPU > 0) begin
	if (Qupls5_pkg::SUPPORT_QUAD_PRECISION||Qupls5_pkg::SUPPORT_CAPABILITIES) begin
		Qupls5_meta_fpu #(.WID(128)) ufpu1
		(
			.rst(rst),
			.clk(clk),
			.clk3x(clk3x),
			.rse_i(fpu0_rse),
			.rse_o(fpu0_rse2),
			.idle(fpu0_idle),
			.stomp(robentry_stomp),
			.rm(3'd0),
			.o({fpu0_resH,fpu0_resA}),
			.we_o(fpu0_we),
			.t({sau0_argD,fpu0_argD}),
			.z(fpu0_predz),
			.cptgt(fpu0_cptgt),
			.done(fpu0_done),
			.exc(fpu0_exc),
			.tlb_v(tlb0_v),
			.adr(agen0_adr),
			.adrv(agen0_v),
			.agen_rse(xpipe_rse[4])
		);
	end
	else begin
		Qupls5_meta_fpu #(.WID(64)) ufpu1
		(
			.rst(rst),
			.clk(clk),
			.clk3x(clk3x),
			.rse_i(fpu0_rse),
			.rse_o(fpu0_rse2),
			.idle(fpu0_idle),
			.stomp(robentry_stomp),
			.rm(3'd0),
			.z(1'b0),
			.cptgt(fpu0_cptgt),
			.o(fpu0_resA),
			.otag(),
			.we_o(fpu0_we),
			.done(fpu0_done),
			.exc(fpu0_exc),
			.tlb_v(tlb0_v),
			.adr(agen0_adr),
			.adrv(agen0_v),
			.agen_rse(xpipe_rse[4])
		);
	end
end
else begin
	assign fpu0_rse2 = {$bits(reservation_station_entry_t){1'b0}};
end
if (Qupls5_pkg::NFPU > 1) begin
	Qupls5_meta_fpu #(.WID(64)) ufpu2
	(
    .rst(rst),
    .clk(clk),
    .clk3x(clk3x),
		.stomp(robentry_stomp),
    .rse_i(fpu1_rse),
    .rse_o(fpu1_rse2),
    .idle(fpu1_idle),
    .rm(3'd0),
    .z(1'b0),
    .cptgt(fpu1_cptgt),
    .o(fpu1_resA),
		.we_o(fpu1_we),
    .otag(),
    .done(fpu1_done),
    .exc(fpu1_exc),
		.tlb_v(tlb1_v),
		.adr(agen1_adr),
		.adrv(agen1_v),
		.agen_rse(xpipe_rse[5])
);
end
else begin
	assign fpu1_rse2 = {$bits(reservation_station_entry_t){1'b0}};
end
end
endgenerate
*/
// =============================================================================
// MEMORY stage
// =============================================================================

wire dram0_more,dram1_more;
wire tlb_miss;
virtual_address_t tlb_missadr;
asid_t tlb_missasid;
rob_ndx_t tlb_missid;
Qupls5_pkg::ex_instruction_t tlb0_op, tlb1_op;
wire [1:0] tlb_missqn;
wire [31:0] pg_fault;
wire [1:0] pg_faultq;
rob_ndx_t pg_fault_rndx;
virtual_address_t ptw_vadr;
physical_address_t ptw_padr;
wire ptw_vv;
wire ptw_pv;
wire page_cross0, page_cross1;

Qupls5_pkg::lsq_ndx_t lsq_heads [0:Qupls5_pkg::LSQ_ENTRIES];

wire dram0_timeout;
wire dram1_timeout;

wire [Qupls5_pkg::NDATA_PORTS-1:0] dcache_load;
wire [Qupls5_pkg::NDATA_PORTS-1:0] dhit2;
reg [Qupls5_pkg::NDATA_PORTS-1:0] dhit;
wire [Qupls5_pkg::NDATA_PORTS-1:0] modified;
wire [1:0] uway [0:Qupls5_pkg::NDATA_PORTS-1];
wb_cmd_request512_t [Qupls5_pkg::NDATA_PORTS-1:0] cpu_request_i;
wb_cmd_request512_t [Qupls5_pkg::NDATA_PORTS-1:0] cpu_request_i2;
wb_cmd_response512_t [Qupls5_pkg::NDATA_PORTS-1:0] cpu_resp_o;
wb_cmd_response512_t [Qupls5_pkg::NDATA_PORTS-1:0] update_data_i;
rob_ndx_t [Qupls5_pkg::NDATA_PORTS-1:0] cpu_request_rndx;

cpu_types_pkg::virtual_address_t [Qupls5_pkg::NDATA_PORTS-1:0] cpu_request_vadr, cpu_request_vadr2;
wire [Qupls5_pkg::NDATA_PORTS-1:0] dump;
wire DCacheLine dump_o[0:Qupls5_pkg::NDATA_PORTS-1];
wire [Qupls5_pkg::NDATA_PORTS-1:0] dump_ack;
wire [Qupls5_pkg::NDATA_PORTS-1:0] dwr;
wire [1:0] dway [0:Qupls5_pkg::NDATA_PORTS-1];

always_comb
if (Qupls5_pkg::SUPPORT_CAPABILITIES) begin
	dhit[0] = dhit2[0] & cap_tag_hit[0];
	if (Qupls5_pkg::NDATA_PORTS > 1) dhit[1] = dhit2[1] & cap_tag_hit[1];
end
else begin
	dhit[0] = dhit2[0];
	if (Qupls5_pkg::NDATA_PORTS > 1) dhit[1] = dhit2[1];
end

Qupls5_lsq ulsq1
(
	.rst(rst),
	.clk(clk),
	.cmd(lsq_cmd),
	.pgh(pgh),
	.rob(rob),
	.lsq(lsq),
	.lsq_tail(lsq_tail)
);

generate begin : gDcache
for (g = 0; g < Qupls5_pkg::NDATA_PORTS; g = g + 1) begin

	always_comb
	begin
//		cpu_request_i[g].cid = g + 1;
		cpu_request_rndx[g] = dramN_id[g];
		cpu_request_i[g].tid = dramN_tid[g];
		cpu_request_i[g].om = wishbone_pkg::MACHINE;
		case(1'b1)
		dramN_store[g]:	cpu_request_i[g].cmd = wishbone_pkg::CMD_STORE;
		dramN_cstore[g]:	cpu_request_i[g].cmd = wishbone_pkg::CMD_STORE;
		dramN_stptr[g]:	cpu_request_i[g].cmd = wishbone_pkg::CMD_STORE;
		dramN_vstore[g]:	cpu_request_i[g].cmd = wishbone_pkg::CMD_STORE;
		dramN_vstore_ndx[g]:	cpu_request_i[g].cmd = wishbone_pkg::CMD_STORE;
		dramN_loadz[g]:	cpu_request_i[g].cmd = wishbone_pkg::CMD_LOADZ;
		dramN_load[g]:	cpu_request_i[g].cmd = wishbone_pkg::CMD_LOAD;
		dramN_vload[g]:	cpu_request_i[g].cmd = wishbone_pkg::CMD_LOAD;
		dramN_vload_ndx[g]:	cpu_request_i[g].cmd = wishbone_pkg::CMD_LOAD;
		dramN_cload[g]:	cpu_request_i[g].cmd = wishbone_pkg::CMD_LOAD;
		dramN_cload_tags[g]:	cpu_request_i[g].cmd = wishbone_pkg::CMD_LOAD;
		default:	cpu_request_i[g].cmd = wishbone_pkg::CMD_NONE;
		endcase
		cpu_request_i[g].bte = wishbone_pkg::LINEAR;
		cpu_request_i[g].cti = (dramN_erc[g] || ERC) ? wishbone_pkg::ERC : wishbone_pkg::CLASSIC;
		cpu_request_i[g].blen = 6'd0;
		cpu_request_i[g].seg = wishbone_pkg::DATA;
//		cpu_request_i[g].asid = asid;
		cpu_request_i[g].cyc = dramN[g]==Qupls5_pkg::DRAMSLOT_READY;
		cpu_request_i[g].stb = dramN[g]==Qupls5_pkg::DRAMSLOT_READY;
		cpu_request_i[g].we = dramN_store[g];
//		cpu_request_i[g].vadr = dramN_vaddr[g];
    cpu_request_vadr[g] <= dramN_vaddr[g];
    cpu_request_i[g].pv = 1'b0;
		cpu_request_i[g].adr = dramN_paddr[g];
		cpu_request_i[g].sz = wishbone_pkg::wb_size_t'(dramN_memsz[g]);
		cpu_request_i[g].dat = dramN_data[g];
		cpu_request_i[g].sel = dramN_sel[g];
		cpu_request_i[g].pl = 8'h00;
		cpu_request_i[g].pri = 4'd7;
		if (dramN_load[g]|dramN_cload[g]|dramN_cload_tags|dramN_vload[g]|dramN_vload_ndx[g]) begin
			cpu_request_i[g].cache = wishbone_pkg::WT_READ_ALLOCATE;
			dramN_ack[g] = cpu_resp_o[g].ack & ~cpu_resp_o[g].rty;
		end
		else begin
			cpu_request_i[g].cache = wishbone_pkg::WT_NO_ALLOCATE;
			dramN_ack[g] = cpu_resp_o[g].ack;
		end
	end

	dcache
	#(.CORENO(CORENO), .CHANNEL(g+1))
	udc1
	(
		.rst(rst),
		.clk(clk),
		.dce(1'b1),
		.snoop_adr(snoop_adr),
		.snoop_v(snoop_v),
		.snoop_cid(snoop_cid),
		.cache_load(dcache_load[g]),
		.hit(dhit2[g]),
		.modified(modified[g]),
		.uway(uway[g]),
		.cpu_req_i(cpu_request_i2[g]),
		.cpu_resp_o(cpu_resp_o[g]),
		.cpu_req_vadr(cpu_request_vadr2[g]),
		.update_data_i(update_data_i[g]),
		.dump(dump[g]),
		.dump_o(dump_o[g]),
		.dump_ack_i(dump_ack[g]),
		.wr(dwr[g]),
		.way(dway[g]),
		.invce(invce),
		.dc_invline(dc_invline),
		.dc_invall(dc_invall)
	);

	dcache_ctrl
	#(.CORENO(CORENO), .CHANNEL(g+1))
	udcctrl1
	(
		.rst_i(rst),
		.clk_i(clk),
		.dce(1'b1),
		.ftam_req(ftadm_req[g]),
		.ftam_resp(ftadm_resp[g]),
		.ftam_full(ftadm_resp[g].rty),
		.acr(),
		.hit(dhit2[g]),
		.modified(modified[g]),
		.cache_load(dcache_load[g]),
		.cpu_request_cancel(cpu_request_cancel),
		.cpu_request_rndx(cpu_request_rndx[g]),
		.cpu_request_i(cpu_request_i[g]),
		.cpu_request_vadr(cpu_request_vadr[g]),
		.cpu_request_i2(cpu_request_i2[g]),
		.cpu_request_vadr2(cpu_request_vadr2[g]),
		.data_to_cache_o(update_data_i[g]),
		.response_from_cache_i(cpu_resp_o[g]),
		.wr(dwr[g]),
		.uway(uway[g]),
		.way(dway[g]),
		.dump(dump[g]),
		.dump_i(dump_o[g]),
		.dump_ack(dump_ack[g]),
		.snoop_adr(snoop_adr),
		.snoop_v(snoop_v),
		.snoop_cid(snoop_cid)
	);

	cap_cache ucapcache1
	(
		.rst(rst),
		.clk(clk),
		.wr(dramN_store[g]),
		.wr_tag(dramN_cstore[g]),
		.load_tags(dramN_cload_tags[g]),
		.adr(dramN_paddr[g]),
		.hit(cap_tag_hit[g]),
		.tagi(dramN_ctago[g]),
		.tago(dramN_ctagi[g]),
		.tagso(dramN_tagsi[g]),
		.req(cap_tag_req[g]),
		.resp(cap_tag_resp[g])
	);

end
if (NDATA_PORTS < 2) begin
	always_comb ftadm_req[1] = {$bits(wb_cmd_request256_t){1'b0}};
	always_comb cap_tag_req[1] = {$bits(wb_cmd_request256_t){1'b0}};
end
end
endgenerate

always_comb
begin
	dramN[0] = dram0;
	dramN_id[0] = dram0_work.rndx;
	dramN_paddr[0] = dram0_work.paddr;
	dramN_vaddr[0] = dram0_work.vaddr;
	dramN_data[0] = dram0_work.data[511:0];
	dramN_ctago[0] = dram0_work.ctag;
	dramN_sel[0] = dram0_work.sel[63:0];
	dramN_store[0] = dram0_work.store;
	dramN_cstore[0] = dram0_work.cstore;
	dramN_stptr[0] = dram0_work.stptr;
	dramN_vstore[0] = dram0_work.vstore;
	dramN_vstore_ndx[0] = dram0_work.vstore_ndx;
	dramN_erc[0] = dram0_work.erc;
	dramN_load[0] = dram0_work.load;
	dramN_loadz[0] = dram0_work.loadz;
	dramN_vload[0] = dram0_work.vload;
	dramN_vload_ndx[0] = dram0_work.vload_ndx;
	dramN_cload[0] = dram0_work.cload;
	dramN_cload_tags[0] = dram0_work.cload_tags;
	dramN_memsz[0] = dram0_work.memsz;
	dramN_tid[0] = dram0_work.tid;
	dram0_ack = dramN_ack[0];
	dram0_ctag = dramN_ctago[0];

	if (Qupls5_pkg::NDATA_PORTS > 1) begin
		dramN[1] = dram1;
		dramN_id[1] = dram1_work.rndx;
		dramN_vaddr[1] = dram1_work.vaddr;
		dramN_paddr[1] = dram1_work.paddr;
		dramN_data[1] = dram1_work.data[511:0];
		dramN_ctago[1] = dram1_work.ctag;
		dramN_sel[1] = dram1_work.sel[63:0];
		dramN_store[1] = dram1_work.store;
		dramN_vstore[1] = dram1_work.vstore;
		dramN_vstore_ndx[1] = dram1_work.vstore_ndx;
		dramN_cstore[1] = dram1_work.cstore;
		dramN_stptr[1] = dram1_work.stptr;
		dramN_erc[1] = dram1_work.erc;
		dramN_load[1] = dram1_work.load;
		dramN_loadz[1] = dram1_work.loadz;
		dramN_vload[1] = dram1_work.vload;
		dramN_vload_ndx[1] = dram1_work.vload_ndx;
		dramN_cload[1] = dram1_work.cload;
		dramN_cload_tags[1] = dram1_work.cload_tags;
		dramN_memsz[1] = dram1_work.memsz;
		dramN_tid[1] = dram1_work.tid;
		dram1_ack = dramN_ack[1];
		dram1_ctag = dramN_ctago[1];
	end
	else
		dram1_ack = 1'b0;
end

always_comb
	stall_tlb0 = (tlb0_v && lsq[lsq_tail.row][lsq_tail.col]==VAL);
always_comb
	stall_tlb1 = (tlb1_v && lsq[lsq_tail.row][lsq_tail.col]==VAL);

/*
reg in_loadq0, in_storeq0;
reg in_loadq1, in_storeq1;
always_comb
begin
	in_loadq0 = 1'b0;
	in_storeq0 = 1'b0;
	in_loadq1 = 1'b0;
	in_storeq1 = 1'b0;
	for (n5 = 0; n5 < 8; n5 = n5 + 1) begin
		if (loadq[n5].op.uop.seqnum==tlb0_sn) in_loadq0 = 1'b1;
		if (loadq[n5].op.uop.seqnum==tlb1_sn) in_loadq1 = 1'b1;
		if (storeq[n5].op.uop.seqnum==tlb0_sn) in_storeq0 = 1'b1;
		if (storeq[n5].op.uop.seqnum==tlb1_sn) in_storeq1 = 1'b1;
	end
end
*/
always_ff @(posedge clk)
	agen0_load_store <=
		rob[agen0_rndx].op.decbus.load|
		rob[agen0_rndx].op.decbus.vload|
		rob[agen0_rndx].op.decbus.store|
		rob[agen0_rndx].op.decbus.vstore
		;
always_ff @(posedge clk)
	agen1_load_store <=
	 	rob[agen1_rndx].op.decbus.load|
		rob[agen1_rndx].op.decbus.vload|
		rob[agen1_rndx].op.decbus.store|
		rob[agen1_rndx].op.decbus.vstore
		;
always_ff @(posedge clk)
	agen0_vlsndx <=
		rob[agen0_rndx].op.decbus.vload_ndx|
		rob[agen0_rndx].op.decbus.vstore_ndx
		;
always_ff @(posedge clk)
	agen1_vlsndx <=
		rob[agen1_rndx].op.decbus.vload_ndx|
		rob[agen1_rndx].op.decbus.vstore_ndx
		;

reg cantlsq0, cantlsq1;
always_comb
begin
	cantlsq0 = 1'b0;
	cantlsq1 = 1'b0;
	foreach (rob[n11]) begin
		if (rob[n11].op.decbus.mem && rob[n11].op.uop.seqnum < rob[agen0_id].op.uop.seqnum && !rob[n11].lsq)
			cantlsq0 = 1'b1;
		if (rob[n11].op.decbus.mem && rob[n11].op.uop.seqnum < rob[agen1_id].op.uop.seqnum && !rob[n11].lsq)
			cantlsq1 = 1'b1;
	end
end

// ToDo: assign this to something
Qupls5_pkg::operating_mode_t ic_miss_om;

mmu #(.CORENO(CORENO), .CHANNEL(3)) ummu1
(
	.rst(rst),
	.clk(clk), 
	.paging_en(paging_en),
	.pebble_en(pebble_en),
	.tlb_pmt_base(32'hFFF80000),
	.ic_miss_adr(ic_miss_adr),
	.ic_miss_asid(ic_miss_asid),
	.ic_miss_om(ic_miss_om),
	.vadr_ir(agen0_op.ins),
	.vadr(agen0_adr),
	.vadr_v(agen0_adrv),
	.vadr_asid(asid[0]),
	.vadr_id(agen0_id),
	.vadr_om(agen0_om),
	.vadr_we(agen0_we),
	.vadr2_ir(agen1_op.ins),
	.vadr2(agen1_adr),
	.vadr2_v(agen1_v),
	.vadr2_asid(asid[0]),
	.vadr2_id(agen1_id),
	.vadr2_om(agen1_om),
	.vadr2_we(agen1_we),
	.padr(tlb0_res),
	.padr2(),
	.tlb_pc_entry(tlb_pc_entry),
	.tlb0_v(tlb0_v),
	.pc_padr_v(pc_tlb_v),
	.pc_padr(pc_tlb_res),
	.commit0_id(commit0_id),
	.commit0_idv(commit0_idv),
	.commit1_id(commit1_id),
	.commit1_idv(commit1_idv),
	.commit2_id(commit2_id),
	.commit2_idv(commit2_idv),
	.commit3_id(commit3_id),
	.commit3_idv(commit3_idv),
	.ftas_req(),
	.ftas_resp(ptable_resp),
	.ftam_req(ftatm_req),
	.ftam_resp(ftatm_resp),
	.fault_o(pg_fault),
	.faultq_o(pg_faultq),
	.fault_rndx(pg_fault_rndx),
	.pe_fault_o()
);


always_comb
begin
	lsq_tail0 = lsq_tail;
	lsq_heads[0] = lsq_head;
	for (n2 = 1; n2 < Qupls5_pkg::LSQ_ENTRIES; n2 = n2 + 1) begin
		lsq_heads[n2].vb = FALSE;
		lsq_heads[n2].row = (lsq_heads[n2-1].row+1) % Qupls5_pkg::LSQ_ENTRIES;
		lsq_heads[n2].col = 0;
	end
end

wire dram0_setready, dram0_setavail;
wire dram1_setready, dram1_setavail;
reg dram0_idv;
reg dram1_idv;
reg dram0_idv2;
reg dram1_idv2;
rob_ndx_t dram0_id;
rob_ndx_t dram1_id;
wire [79:0] dram0_sel;
wire [79:0] dram1_sel;

always_comb
	dram0_id = lsq[mem0_lsndx.row][mem0_lsndx.col].rndx;
always_comb
	dram1_id = lsq[mem1_lsndx.row][mem1_lsndx.col].rndx;
always_comb
	dram0_idv =	mem0_lsndxv && !robentry_stomp[dram0_id] && !dram0_idv2;
always_comb
	dram1_idv =	mem1_lsndxv && !robentry_stomp[dram1_id] && !dram1_idv2 && Qupls5_pkg::NDATA_PORTS > 1;

always_ff @(posedge clk)
if (rst)
	dram0_idv2 <= INV;
else
	dram0_idv2 <= dram0_idv;
always_ff @(posedge clk)
if (rst)
	dram1_idv2 <= INV;
else
	dram1_idv2 <= dram1_idv;

Qupls5_mem_done udrdn1
(
	.rst(rst),
	.clk(clk),
	.load(dram0_work.load|dram0_work.vload|dram0_work.vload_ndx),
	.store(dram0_work.store|dram0_work.vstore|dram0_work.vstore_ndx),
	.cload(dram0_work.cload),
	.cstore(dram0_work.cstore),
	.cload_tags(dram0_work.cload_tags),
	.dram_oper(dram0_oper),
	.dram_idv(dram0_idv),
	.dram_id(dram0_id), 
	.stomp(robentry_stomp),
	.dram_stomp(dram0_stomp),
	.done(dram0_done)
);

function fnVirt2PhysReady;
input Qupls5_pkg::lsq_ndx_t lsndx;
begin
	if (lsq[lsndx.row][lsndx.col].agen==1'b1)
		fnVirt2PhysReady = 1'b1;
	else
		fnVirt2PhysReady = 1'b0;
end
endfunction

Qupls5_mem_timeout_flag umtf0(dram0_work, dram0_timeout);

Qupls5_mem_set_state usms0
(
	.state_i(dram0),
	.lsndxv_i(mem0_lsndxv),
	.idv_i(dram0_idv),
	.setavail_o(dram0_setavail),
	.setready_o(dram0_setready)
);

Qupls5_mem_state udrst0
(
	.rst_i(rst),
	.clk_i(clk),
	.ack_i(dram0_ack),
	.done_i(dram0_done),
	.more_i(dram0_more & ~page_cross0),
	.set_ready_i(dram0_setready),
	.set_avail_i(dram0_timeout|dram0_stomp|dram0_setavail),
	.state_o(dram0)
);

Qupls5_mem_more ummore0
(
	.rst_i(rst),
	.clk_i(clk),
	.state_i(dram0),
	.sel_i(dram0_sel),
	.more_o(dram0_more)
);

Qupls5_pkg::lsq_entry_t lsqe0,lsqe1;
always_comb
	lsqe0 = lsq[mem0_lsndx.row][mem0_lsndx.col];
always_comb
	lsqe1 = lsq[mem1_lsndx.row][mem1_lsndx.col];

Qupls5_set_dram_work #(.CORENO(CORENO), .LSQNO(0)) usdr1 (
	.rst_i(rst),
	.clk_i(clk),
	.rob_i(rob),
	.stomp_i(robentry_stomp),
	.robentry_done_i(robentry_done),
	.lsndxv_i(mem0_lsndxv),
	.dram_state_i(dram0),
	.dram_done_i(dram0_done),
	.dram_more_i(dram0_more),
	.dram_idv_i(dram0_idv),
	.dram_idv2_i(dram0_idv2),
	.dram_ack_i(dram0_ack),
	.dram_stomp_i(dram0_stomp),
	.cpu_dat_i(cpu_resp_o[0].dat),
	.lsq_i(lsqe0),
	.dram_oper_o(dram0_oper),
	.dram_work_o(dram0_work),
	.page_cross_o(page_cross0),
	.sel_o(dram0_sel)
);

// Modules for second memory port.

generate begin : gMemory2
	if (Qupls5_pkg::SUPPORT_MEM5) begin

		Qupls5_mem_done udrdn1
		(
			.rst(rst),
			.clk(clk),
			.load(dram1_work.load|dram1_work.vload|dram1_work.vload_ndx),
			.store(dram1_work.store|dram1_work.vstore|dram1_work.vstore_ndx),
			.cload(dram1_work.cload),
			.cstore(dram1_work.cstore),
			.cload_tags(dram1_work.cload_tags),
			.dram_oper(dram1_oper),
			.dram_idv(dram1_idv),
			.dram_id(dram1_id), 
			.stomp(robentry_stomp),
			.dram_stomp(dram1_stomp),
			.done(dram1_done)
		);

		Qupls5_mem_timeout_flag umtf1(dram1_work, dram1_timeout);

		Qupls5_mem_set_state usms1
		(
			.state_i(dram1),
			.lsndxv_i(mem1_lsndxv),
			.idv_i(dram1_idv),
			.setavail_o(dram1_setavail),
			.setready_o(dram1_setready)
		);

		Qupls5_mem_state udrst1
		(
			.rst_i(rst),
			.clk_i(clk),
			.ack_i(dram1_ack),
			.done_i(dram1_done),
			.more_i(dram1_more & ~page_cross1),
			.set_ready_i(dram1_setready),
			.set_avail_i(dram1_timeout|dram1_stomp|dram1_setavail),
			.state_o(dram1)
		);

		Qupls5_mem_more ummore1
		(
			.rst_i(rst),
			.clk_i(clk),
			.state_i(dram1),
			.sel_i(dram1_sel),
			.more_o(dram1_more)
		);

		Qupls5_set_dram_work #(.CORENO(CORENO), .LSQNO(1)) usdr2 (
			.rst_i(rst),
			.clk_i(clk),
			.rob_i(rob),
			.stomp_i(robentry_stomp),
			.robentry_done_i(robentry_done),
			.lsndxv_i(mem1_lsndxv),
			.dram_state_i(dram1),
			.dram_done_i(dram1_done),
			.dram_more_i(dram1_more),
			.dram_idv_i(dram1_idv),
			.dram_idv2_i(dram1_idv2),
			.dram_ack_i(dram1_ack),
			.dram_stomp_i(dram1_stomp),
			.cpu_dat_i(cpu_resp_o[1].dat),
			.lsq_i(lsqe1),
			.dram_oper_o(dram1_oper),
			.dram_work_o(dram1_work),
			.page_cross_o(page_cross1),
			.sel_o(dram1_sel)
		);

	end
	else begin
		assign dram1_done = TRUE;
		assign dram1_timeout = FALSE;
		assign dram1 = Qupls5_pkg::DRAMSLOT_AVAIL;
		assign dram1_more = FALSE;
		assign dram1_oper = {$bits(dram_oper_t){1'b0}};
		assign dram1_work = {$bits(dram_work_t){1'b0}};
	end
end
endgenerate


// =============================================================================
// Commit stage combo logic
// =============================================================================

Qupls5_pkg::rob_bitmask_t empty_bmp;
reg rob_empty;
always_comb
foreach (rob[n1])
	empty_bmp[n1] = ~rob[n1].v;
always_comb
	rob_empty = &empty_bmp;


// Figure out how many instructions can be committed.
// If there is an oddball instruction (eg. CSR, RTE) then only commit up until
// the oddball. Also, if there is an exception, commit only up until the 
// exception. Otherwise commit instructions that are not valid or are valid
// and done. Do not commit invalid instructions at the tail of the queue.

always_comb
	if (head[0] > tails[0])
		cmtlen = head[0]-tails[0];
	else
		cmtlen = Qupls5_pkg::ROB_ENTRIES+head[0]-tails[0];

/*
										(
											head[0] == tails[0] || head[0] == tails[1] || head[0] == tails[2] || head[0] == tails[3] ||
											head[0] == tails[4] || head[0] == tails[5] || head[0] == tails[6] || head[0] == tails[7]);
*/
always_comb
	foreach(cmttlb[n51])
		cmttlb[n51] = (rob[head[n51]].v && rob[head[n51]].lsq && !lsq[rob[head[n51]].lsqndx.row][rob[head[n51]].lsqndx.col].agen);

Qupls5_commit_count
#(.COMMIT_WIDTH(COMMIT_WIDTH))
ucmtcnt1
(
	.rst(rst),
	.clk(clk),
	.rob(rob),
	.head0(head[0]),
	.head1(head[1]),
	.head2(head[2]),
	.head3(head[3]),
	.head4(head[4]),
	.head5(head[5]),
	.tails(tails),
	.cmtcnt(cmtcnt),
	.do_commit(do_commit),
	.htcolls(htcolls)
);

always_comb
begin
	cmtbr = FALSE;
	for (n52 = 0; n52 < MWIDTH; n52 = n52 + 1)
		cmtbr = cmtbr | (rob[head[n52]].op.decbus.br & rob[head[n52]].v);
	cmtbr = cmtbr & do_commit;
end

always_comb
begin
	int_commit = 1'b0;
	if (rob[head[0]].v && &rob[head[0]].done && rob[head[0]].op.hwi_level > cr0.ipl)//fnIsIrq(rob[head[0]].op.ins))
		int_commit = 1'b1;
	else if (((rob[head[0]].v && &rob[head[0]].done) || !rob[head[0]].v) &&
					(rob[head[1]].v && &rob[head[1]].done && rob[head[1]].op.hwi_level > cr0.ipl /*fnIsIrq(rob[head[1]].op.ins*/))
		int_commit = MWIDTH > 1;
	else if (((rob[head[0]].v && &rob[head[0]].done) || !rob[head[0]].v) &&
					 ((rob[head[1]].v && &rob[head[1]].done) || !rob[head[1]].v) &&
					(rob[head[2]].v && &rob[head[2]].done && rob[head[2]].op.hwi_level > cr0.ipl /*fnIsIrq(rob[head[2]].op.ins*/))
		int_commit = MWIDTH > 2;
	else if (((rob[head[0]].v && &rob[head[0]].done) || !rob[head[0]].v) &&
					 ((rob[head[1]].v && &rob[head[1]].done) || !rob[head[1]].v) &&
					 ((rob[head[2]].v && &rob[head[2]].done) || !rob[head[2]].v) &&
					(rob[head[3]].v && &rob[head[3]].done && rob[head[3]].op.hwi_level > cr0.ipl /*fnIsIrq(rob[head[3]].op.ins*/))
		int_commit = MWIDTH > 3;
end


// Stall for vector load.
wire pe_vec_stall;
edge_det edvs1 (
	.rst(rst),
	.clk(clk),
	.ce(advance_pipeline),
	.i(rob[head[0]].v && (rob[head[0]].op.decbus.rex || rob[head[0]].excv)),
	.pe(pe_vec_stall),
	.ne(),
	.ee()
);

always_ff @(posedge clk)
if (rst)
	vec_stall2 <= FALSE;
else
	vec_stall2 <= pe_vec_stall;

reg anyout0;
always_comb
begin
	anyout0 = 1'b0;
	foreach (rob[n30]) begin
		if (rob[n30].out[0])
			anyout0 = 1'b1;
	end
end

// =============================================================================
// =============================================================================
// Registered Logic
// =============================================================================
// =============================================================================

reg load_lsq_argc;

generate begin : gXpipe0Station
	if (Qupls5_pkg::SUPPORT_XPIPE0) begin
Qupls5_reservation_station #(
	.MWIDTH(MWIDTH),
	.FUNCUNIT(4'd0),
	.NRSE(NRSE_XPIPE0),
	.NSARG(3),
	.NREG_RPORTS(RS_NREG_RPORTS),
	.NREG_WPORTS(NREG_WPORTS),
	.RC(0),
	.DISPATCH_MAP(6'b000001),
	.RL_STRATEGY(RL_STRATEGY)
)
uxpipe0st
(
	.rst(rst),
	.clk(clk),
	.clk2x(clk2x),
	.available(xpipe0_available),
	.busy(rs_busy[0]),
	.stall(xpipe0_full),
	.stomp(robentry_stomp),
	.issue(),//sau0_issue),//robentry_issue[sau0_rndx]),
	.rse_i(rse),
	.rse_o(xpipe_rse[0]),
	.rf_oper_i(rf_oper),
	.bypass_i(),
	.wp_oper_tap_i(wp_tap),
	.cap_rf_oper_i(cap_rf_oper),
	.cap_wp_oper_tap_i(cap_wp_tap),
	.req_pRn(bRs[0]),
	.req_pRnv(bRsv[0]),
	.req_FPCSRndx(),
	.req_FPCSRv(),
	.fp_sync(1'b0),
	.FPCSR(64'd0),
	.FPCSRv(INV),
	.lfa(lfa[0]),
	.rob(rob)
);
	end
	else begin
		assign rs_busy[0] = 16'd0;
		assign bRs[0] = 40'd0;
		assign bRsv[0] = 4'b0;
		assign lfa[0] = 64'd0;
	end
end
endgenerate
/*
Qupls5_reservation_station #(
	.MWIDTH(MWIDTH),
	.FUNCUNIT(4'd2),
	.NRSE(NRSE_IMUL),
	.NSARG(3),
	.NREG_RPORTS(RS_NREG_RPORTS),
	.NREG_WPORTS(NREG_WPORTS),
	.RC(0),
	.DISPATCH_MAP(6'b000010),
	.RL_STRATEGY(RL_STRATEGY)
)
uimulst0
(
	.rst(rst),
	.clk(clk),
	.available(imul0_available),
	.busy(rs_busy[2]),
	.stall(imul0_full),
	.stomp(robentry_stomp),
	.issue(),
	.rse_i(rse),
	.rse_o(imul0_rse),
	.rf_oper_i(rf_oper),
	.bypass_i(),
	.wp_oper_tap_i(wp_tap),
	.req_pRn(bRs[2]),
	.req_pRnv(bRsv[2]),
	.req_FPCSRndx(),
	.req_FPCSRv(),
	.fp_sync(1'b0),
	.FPCSR(64'd0),
	.FPCSRv(INV)
);
*/

always_ff @(posedge clk) sau0_ldd <= sau0_ld;
/*
generate begin : gIDivStation
if (Qupls5_pkg::SUPPORT_IDIV)
Qupls5_reservation_station #(
	.MWIDTH(MWIDTH),
	.FUNCUNIT(4'd3),
	.NRSE(NRSE_IDIV),
	.NSARG(2),
	.NREG_RPORTS(RS_NREG_RPORTS),
	.NREG_WPORTS(NREG_WPORTS),
	.RC(0),
	.DISPATCH_MAP(6'b000010),
	.RL_STRATEGY(RL_STRATEGY)
)
uidivst0
(
	.rst(rst),
	.clk(clk),
	.available(1'b1),
	.busy(rs_busy[3]),
	.stall(!idiv0_done||idiv0_full),
	.stomp(robentry_stomp),
	.issue(idiv0_ld),
	.rse_i(rse),
	.rse_o(idiv0_rse),
	.rf_oper_i(rf_oper),
	.bypass_i(),
	.wp_oper_tap_i(wp_tap),
	.req_pRn(bRs[3]),
	.req_pRnv(bRsv[3]),
	.fp_sync(1'b0)
);
else begin
end
end
endgenerate
*/

generate begin : gXpipe1Station
	if (Qupls5_pkg::SUPPORT_XPIPE1) begin
		Qupls5_reservation_station #(
			.MWIDTH(MWIDTH),
			.FUNCUNIT(4'd1),
			.NRSE(NRSE_XPIPE1),
			.NSARG(3),
			.NREG_RPORTS(RS_NREG_RPORTS),
			.NREG_WPORTS(NREG_WPORTS),
			.RC(0),
			.DISPATCH_MAP(6'b000010),
			.RL_STRATEGY(RL_STRATEGY)
		)
		uxpipe1st
		(
			.rst(rst),
			.clk(clk),
			.clk2x(clk2x),
			.available(xpipe1_available),
			.busy(rs_busy[1]),
			.stall(xpipe1_full),
			.stomp(robentry_stomp),
			.issue(),//robentry_issue[sau0_rndx]),
			.rse_i(rse),
			.rse_o(xpipe_rse[1]),
			.rf_oper_i(rf_oper),
			.bypass_i(),
			.wp_oper_tap_i(wp_tap),
			.cap_rf_oper_i(cap_rf_oper),
			.cap_wp_oper_tap_i(cap_wp_tap),
			.req_pRn(bRs[1]),
			.req_pRnv(bRsv[1]),
			.fp_sync(1'b0),
			.req_FPCSRndx(),
			.req_FPCSRv(),
			.FPCSR(64'd0),
			.FPCSRv(INV),
			.lfa(lfa[1]),
			.rob(rob)
		);
	end
	else begin
		assign rs_busy[1] = 16'b0;
		assign bRs[1] = 40'd0;
		assign bRsv[1] = 4'b0;
		assign lfa[1] = 64'd0;
	end
end
endgenerate

generate begin : gXpipe2Station
	if (Qupls5_pkg::SUPPORT_XPIPE2) begin
		Qupls5_reservation_station #(
			.MWIDTH(MWIDTH),
			.FUNCUNIT(4'd2),
			.NRSE(NRSE_XPIPE2),
			.NSARG(3),
			.NREG_RPORTS(RS_NREG_RPORTS),
			.NREG_WPORTS(NREG_WPORTS),
			.RC(0),
			.DISPATCH_MAP(6'b000100),
			.RL_STRATEGY(RL_STRATEGY)
		)
		uxpipe2st
		(
			.rst(rst),
			.clk(clk),
			.clk2x(clk2x),
			.available(1'b1),
			.busy(rs_busy[2]),
			.stall(xpipe2_full),
			.stomp(robentry_stomp),
			.issue(),//robentry_issue[sau0_rndx]),
			.rse_i(rse),
			.rse_o(xpipe_rse[2]),
			.rf_oper_i(rf_oper),
			.bypass_i(),
			.wp_oper_tap_i(wp_tap),
			.cap_rf_oper_i(cap_rf_oper),
			.cap_wp_oper_tap_i(cap_wp_tap),
			.req_pRn(bRs[2]),
			.req_pRnv(bRsv[2]),
			.fp_sync(1'b0),
			.req_FPCSRndx(),
			.req_FPCSRv(),
			.FPCSR(64'd0),
			.FPCSRv(INV),
			.lfa(lfa[2]),
			.rob(rob)
		);
	end
	else begin
		assign rs_busy[2] = 16'b0;
		assign bRs[2] = 40'd0;
		assign bRsv[2] = 4'b0;
		assign lfa[2] = 64'd0;
	end
end
endgenerate

generate begin : gXpipe3Station
	if (Qupls5_pkg::SUPPORT_XPIPE3) begin
		Qupls5_reservation_station #(
			.MWIDTH(MWIDTH),
			.FUNCUNIT(4'd3),
			.NRSE(NRSE_XPIPE3),
			.NSARG(3),
			.NREG_RPORTS(RS_NREG_RPORTS),
			.NREG_WPORTS(NREG_WPORTS),
			.RC(0),
			.DISPATCH_MAP(6'b001000),
			.RL_STRATEGY(RL_STRATEGY)
		)
		uxpipe3st
		(
			.rst(rst),
			.clk(clk),
			.clk2x(clk2x),
			.available(1'b1),
			.busy(rs_busy[3]),
			.stall(xpipe3_full),
			.stomp(robentry_stomp),
			.issue(),//robentry_issue[sau0_rndx]),
			.rse_i(rse),
			.rse_o(xpipe_rse[3]),
			.rf_oper_i(rf_oper),
			.bypass_i(),
			.wp_oper_tap_i(wp_tap),
			.cap_rf_oper_i(cap_rf_oper),
			.cap_wp_oper_tap_i(cap_wp_tap),
			.req_pRn(bRs[3]),
			.req_pRnv(bRsv[3]),
			.fp_sync(1'b0),
			.req_FPCSRndx(),
			.req_FPCSRv(),
			.FPCSR(64'd0),
			.FPCSRv(INV),
			.lfa(lfa[3]),
			.rob(rob)
		);
	end
	else begin
		assign rs_busy[3] = 16'b0;
		assign bRs[3] = 40'd0;
		assign bRsv[3] = 4'b0;
		assign lfa[3] = 64'd0;
	end
end
endgenerate

always_ff @(posedge clk) sau1_ldd <= sau1_ld;

wire fpu0_iq_rd_rst_busy, fpu0_iq_wr_rst_busy;
wire fpu0_iq_data_valid;
wire fpu0_iq_underflow;
wire fpu0_iq_wr_en = fpu0_rndxv;
wire fpu0_iq_rd_en = fpu0_idle;

/*
generate begin : gFpuStat
	for (g = 0; g < Qupls5_pkg::NFMA; g = g + 1) begin
		case (g)
		0:
			begin
				Qupls5_reservation_station #(
					.MWIDTH(MWIDTH),
					.FUNCUNIT(4'd4),
					.NRSE(NRSE_FMA),
					.NSARG(3+Qupls5_pkg::SUPPORT_FDP),
					.NREG_RPORTS(RS_NREG_RPORTS),
					.NREG_WPORTS(NREG_WPORTS),
					.RC(1),
					.DISPATCH_MAP(6'b010000),
					.RL_STRATEGY(RL_STRATEGY),
					.FPUNIT(TRUE)
				)
				ufmast1
				(
					.rst(rst),
					.clk(clk),
					.available(fma0_available),
					.busy(rs_busy[4]),
					.stall(fma0_full),
					.stomp(robentry_stomp),
					.issue(),//robentry_issue[sau0_rndx]),
					.rse_i(rse),
					.rse_o(fma0_rse),
					.rf_oper_i(rf_oper),
					.bypass_i(),
					.wp_oper_tap_i(wp_tap),
					.req_pRn(bRs[4]),
					.req_pRnv(bRsv[4]),
					.req_FPCSRndx(bFPCSRndx[4]),
					.req_FPCSRv(bFPCSRv[4]),
					.fp_sync(fnFPSync(1)),
					.FPCSR(fnFPCSR(bFPCSRndx[4])),
					.FPCSRv(fnFPCSRv(bFPCSRndx[4])&bFPCSRv[4])
				);
			end
		1:
				Qupls5_reservation_station #(
					.MWIDTH(MWIDTH),
					.FUNCUNIT(4'd5),
					.NRSE(NRSE_FMA),
					.NSARG(3+Qupls5_pkg::SUPPORT_FDP),
					.NREG_RPORTS(RS_NREG_RPORTS),
					.NREG_WPORTS(NREG_WPORTS),
					.RC(1),
					.DISPATCH_MAP(6'b010000),
					.RL_STRATEGY(RL_STRATEGY),
					.FPUNIT(TRUE)
				)
				ufmast2
				(
					.rst(rst),
					.clk(clk),
					.available(fma1_available),
					.busy(rs_busy[5]),
					.stall(fma1_full),
					.stomp(robentry_stomp),
					.issue(),//robentry_issue[sau0_rndx]),
					.rse_i(rse),
					.rse_o(fma1_rse),
					.rf_oper_i(rf_oper),
					.bypass_i(),
					.wp_oper_tap_i(wp_tap),
					.req_pRn(bRs[5]),
					.req_pRnv(bRsv[5]),
					.fp_sync(fnFPSync(1)),
					.req_FPCSRndx(bFPCSRndx[5]),
					.req_FPCSRv(bFPCSRv[5]),
					.FPCSR(fnFPCSR(bFPCSRndx[5])),
					.FPCSRv(fnFPCSRv(bFPCSRndx[5])&bFPCSRv[5])
				);
		endcase
	end

	for (g = 0; g < Qupls5_pkg::NFPU; g = g + 1) begin
		case (g)
		0,1:
				Qupls5_reservation_station #(
					.MWIDTH(MWIDTH),
					.FUNCUNIT(4'd2),
					.NRSE(NRSE_FPU),
					.NSARG(3),
					.NREG_RPORTS(NREG_RPORTS),
					.NREG_WPORTS(NREG_WPORTS),
					.RC(1),
					.DISPATCH_MAP(6'b000100),
					.RL_STRATEGY(RL_STRATEGY),
					.FPUNIT(TRUE)
				)
				ufpust1
				(
					.rst(rst),
					.clk(clk),
					.available(fpu0_available),
					.busy(rs_busy[2]),
					.stall(fpu0_full),
					.stomp(robentry_stomp),
					.issue(),//robentry_issue[sau0_rndx]),
					.rse_i(rse),
					.rse_o(fpu0_rse),
					.rf_oper_i(rf_oper),
					.bypass_i(),
					.wp_oper_tap_i(wp_tap),
					.req_pRn(bRs[2]),
					.req_pRnv(bRsv[2]),
					.fp_sync(fnFPSync(1)),
					.req_FPCSRndx(bFPCSRndx[2]),
					.req_FPCSRv(bFPCSRv[2]),
					.FPCSR(fnFPCSR(bFPCSRndx[2])),
					.FPCSRv(fnFPCSRv(bFPCSRndx[2])&bFPCSRv[2])
				);
		2:
				Qupls5_reservation_station #(
					.MWIDTH(MWIDTH),
					.FUNCUNIT(4'd3),
					.NRSE(NRSE_FPU),
					.NSARG(3),
					.NREG_RPORTS(NREG_RPORTS),
					.NREG_WPORTS(NREG_WPORTS),
					.RC(1),
					.DISPATCH_MAP(6'b001000),
					.RL_STRATEGY(RL_STRATEGY),
					.FPUNIT(TRUE)
				)
				ufpust2
				(
					.rst(rst),
					.clk(clk),
					.available(fpu1_available),
					.busy(rs_busy[3]),
					.stall(fpu1_full),
					.stomp(robentry_stomp),
					.issue(),//robentry_issue[sau0_rndx]),
					.rse_i(rse),
					.rse_o(fpu1_rse),
					.rf_oper_i(rf_oper),
					.bypass_i(),
					.wp_oper_tap_i(wp_tap),
					.req_pRn(bRs[3]),
					.req_pRnv(bRsv[3]),
					.fp_sync(fnFPSync(1)),
					.req_FPCSRndx(bFPCSRndx[3]),
					.req_FPCSRv(bFPCSRv[3]),
					.FPCSR(fnFPCSR(bFPCSRndx[3])),
					.FPCSRv(fnFPCSRv(bFPCSRndx[3])&bFPCSRv[3])
				);
		default:	;
		endcase
	end
end
endgenerate
*/
// 0 to 3 = reg read stage
// 4 to 6
// 7 to 10 = reg read stage
// 11 to 13
// 14 to 17 = reg read stage
// 18 to 20
// 21 to 24 = reg read stage
// 25 to 27
/*
generate begin : gDecimalFloat
	if (NDFPU > 0) begin
		Qupls5_pair_reservation_station #(
			.MWIDTH(MWIDTH),
			.FUNCUNIT(4'd13),
			.NRSE(NRSE_DFLT),
			.NSARG(3),
			.NREG_RPORTS(RS_NREG_RPORTS),
			.NREG_WPORTS(NREG_WPORTS),
			.RC(1),
			.DISPATCH_MAP(6'b010000),
			.RL_STRATEGY(RL_STRATEGY)
		)
		udfpust1
		(
			.rst(rst),
			.clk(clk),
			.available(fpu0_available),
			.busy(rs_busy[10]),
			.stall(dfpu0_full),
			.stomp(robentry_stomp),
			.issue(),//robentry_issue[sau0_rndx]),
			.rse_i(rse),
			.rse_o(dfpu0_rse),
			.rf_oper_i(rf_oper),
			.bypass_i(),
			.wp_oper_tap_i(wp_tap),
			.req_pRn(bRs[10]),
			.req_pRnv(bRsv[10]),
			.req_FPCSRndx(),
			.req_FPCSRv(),
			.fp_sync(1'b0),
			.FPCSR(64'd0),
			.FPCSRv(INV)
		);
	end
end
endgenerate
*/
/*
Qupls5_reservation_station #(
	.MWIDTH(MWIDTH),
	.FUNCUNIT(4'd7),
	.NRSE(NRSE_FCU),
	.NSARG(3),
	.NREG_RPORTS(RS_NREG_RPORTS),
	.NREG_WPORTS(NREG_WPORTS),
	.RC(0),
	.DISPATCH_MAP(6'b000100),
	.RL_STRATEGY(RL_STRATEGY)
)
ubrast1
(
	.rst(rst),
	.clk(clk),
	.available(1'b1),
	.busy(rs_busy[7]),
	.stall(fcu_full),
	.stomp(robentry_stomp),
	.issue(),//robentry_issue[sau0_rndx]),
	.rse_i(rse),
	.rse_o(fcu_rse),
	.rf_oper_i(rf_oper),
	.bypass_i(),
	.wp_oper_tap_i(wp_tap),
	.req_pRn(bRs[7]),
	.req_pRnv(bRsv[7]),
	.fp_sync(1'b0),
	.req_FPCSRndx(),
	.req_FPCSRv(),
	.FPCSR(64'd0),
	.FPCSRv(INV)
);
*/

generate begin : gXpipe4RS
if (Qupls5_pkg::SUPPORT_XPIPE4)
Qupls5_reservation_station #(
	.MWIDTH(MWIDTH),
	.FUNCUNIT(4'd4),
	.NRSE(NRSE_XPIPE4),
	.NSARG(3),
	.NREG_RPORTS(RS_NREG_RPORTS),
	.NREG_WPORTS(NREG_WPORTS),
	.RC(0),
	.DISPATCH_MAP(6'b010000),
	.RL_STRATEGY(RL_STRATEGY)
)
uxpipe4st
(
	.rst(rst),
	.clk(clk),
	.clk2x(clk2x),
	.available(1'b1),
	.busy(rs_busy[4]),
	.stall(!agen0_idle||xpipe4_stall),
	.stomp(robentry_stomp),
	.issue(),//robentry_issue[sau0_rndx]),
	.rse_i(rse),
	.rse_o(xpipe_rse[4]),
	.rf_oper_i(rf_oper),
	.bypass_i(),
	.wp_oper_tap_i(wp_tap),
	.cap_rf_oper_i(cap_rf_oper),
	.cap_wp_oper_tap_i(cap_wp_tap),
	.req_pRn(bRs[4]),
	.req_pRnv(bRsv[4]),
	.fp_sync(1'b0),
	.req_FPCSRndx(),
	.req_FPCSRv(),
	.FPCSR(64'd0),
	.FPCSRv(INV),
	.lfa(lfa[4]),
	.rob(rob)
);
else begin
	assign rs_busy[4] = 16'b0;
	assign xpipe_rse[4] = {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};
	assign bRs[4] = 40'd0;
	assign bRsv[4] = 4'b0;
	assign lfa[4] = 64'd0;
end
end
endgenerate


generate begin : gXpipe5RS
if (Qupls5_pkg::SUPPORT_XPIPE5)
Qupls5_reservation_station #(
	.MWIDTH(MWIDTH),
	.FUNCUNIT(4'd5),
	.NRSE(NRSE_XPIPE5),
	.NSARG(3),
	.NREG_RPORTS(RS_NREG_RPORTS),
	.NREG_WPORTS(NREG_WPORTS),
	.RC(0),
	.DISPATCH_MAP(6'b100000),
	.RL_STRATEGY(RL_STRATEGY)
)
uxpipe5st
(
	.rst(rst),
	.clk(clk),
	.clk2x(clk2x),
	.available(1'b1),
	.busy(rs_busy[5]),
	.stall(!agen1_idle||xpipe5_stall),
	.stomp(robentry_stomp),
	.issue(),//robentry_issue[sau0_rndx]),
	.rse_i(rse),
	.rse_o(xpipe_rse[5]),
	.rf_oper_i(rf_oper),
	.bypass_i(),
	.wp_oper_tap_i(wp_tap),
	.cap_rf_oper_i(cap_rf_oper),
	.cap_wp_oper_tap_i(cap_wp_tap),
	.req_pRn(bRs[5]),
	.req_pRnv(bRsv[5]),
	.fp_sync(1'b0),
	.req_FPCSRndx(),
	.req_FPCSRv(),
	.FPCSR(64'd0),
	.FPCSRv(INV),
	.lfa(lfa[5]),
	.rob(rob)
);
else begin
	assign rs_busy[5] = 16'b0;
	assign xpipe_rse[5] = {$bits(Qupls5_pkg::reservation_station_entry_t){1'b0}};
	assign bRs[5] = 40'd0;
	assign bRsv[5] = 4'b0;
	assign lfa[5] = 64'd0;
end
end
endgenerate

generate begin : gCapRS
if (Qupls5_pkg::SUPPORT_CAPABILITIES)
Qupls5_cap_reservation_station #(
	.MWIDTH(MWIDTH),
	.FUNCUNIT(4'd6),
	.NRSE(NRSE_XPIPE6),
	.NSARG(3),
	.NREG_RPORTS(RS_NREG_RPORTS),
	.NREG_WPORTS(1),
	.RC(0),
	.DISPATCH_MAP(1'b1),
	.RL_STRATEGY(RL_STRATEGY)
)
ucapxpipest
(
	.rst(rst),
	.clk(clk),
	.available(1'b1),
	.busy(cap_rs_busy),
	.stall(1'b0),
	.stomp(robentry_stomp),
	.issue(),//robentry_issue[sau0_rndx]),
	.rse_i(cap_rse),
	.rse_o(xpipe_rse[6]),
	.rf_oper_i(cap_rf_oper),
	.bypass_i(),
	.wp_oper_tap_i(wp_tap),
	.cap_wp_oper_tap_i(cap_wp_tap),
	.req_pRn(bRs[6]),
	.req_pRnv(bRsv[6]),
	.fp_sync(1'b0),
	.req_FPCSRndx(),
	.req_FPCSRv(),
	.FPCSR(64'd0),
	.FPCSRv(INV)
//	.lfa(lfa[6])
);
else begin
	assign cap_rs_busy = 16'b0;
	assign xpipe_rse[6] = {$bits(Qupls5_pkg::cap_reservation_station_entry_t){1'b0}};
	assign bRs[6] = 40'd0;
//	assign cap_bRs = 36'd0;
//	assign cap_bRsv = 4'b0;
end
end
endgenerate
assign lfa[6] = 64'd0;

/*
reg fcu_reset_state;
always_comb
	fcu_reset_state = fcu_state1 && rob[fcu_rse.rndx].v && fcu_v3 && !robentry_stomp[fcu_rse.rndx] 
		&& (bs_idle_oh||bs_done_oh||branch_state==Qupls5_pkg::BS_DONE2) && fcu_idv;
*/ 	
always_comb
	dc_get = !(branchmiss)// || (branch_state < Qupls5_pkg::BS_CAPTURE_MISSPC && !bs_idle_oh))
//		&& advance_pipeline
		&& room_for_que
//		&& (!stomp_que || stomp_quem)
		;

always_comb
	agen0_done = agen0_rse.v ? tlb0_v | (|pg_fault && pg_faultq==2'd1) | agen0_rse.excv : TRUE;
always_comb
	agen1_done = agen1_rse.v ? tlb1_v | (|pg_fault && pg_faultq==2'd2) | agen1_rse.excv : TRUE;

// Validation of the STORE source operand.

Qupls5_pkg::operand_t store_operi, store_opero, store_opero1;
always_comb
begin
	store_operi = {$bits(Qupls5_pkg::operand_t){1'b0}};
	store_operi.v = lsq[lsq_head.row][lsq_head.col].datav;
	store_operi.val = store_opero.val;
	store_operi.flags = 8'h00;
	store_operi.aRn = lsq[lsq_head.row][lsq_head.col].aRc;
	store_operi.pRn = lsq[lsq_head.row][lsq_head.col].pRc;
	store_operi.aRnv = lsq[lsq_head.row][lsq_head.col].v;	// ToDo: fix this detect aRegv
end

// Issue register read request for store operand. The register value will
// appear on the prn bus and be picked up by the register validation module.
Qupls5_lsq_reg_read_req ulrrr1
(
	.rst(rst),
	.clk(clk),
	.lsq_head(lsq_head),
	.lsqe(lsq[lsq_head.row][lsq_head.col]),
	.id(store_argC_id),
	.id1(store_argC_id1),
	.bRs(bRs[7]),
	.bRsv(bRsv[7])
);

Qupls5_validate_operand #(
	.MWIDTH(MWIDTH),
	.NREG_PORTS(NREG_RPORTS),
	.NREG_WPORTS(NREG_WPORTS),
	.NENTRY(1)
)
uvLSsrcC
(
	.rf_oper_i(rf_oper),
	.oper_i(store_operi),
	.oper_o(store_opero1),
	.bypass_i({$bits(Qupls5_pkg::operand_t){1'b0}}),
	.wp_hist_i()//wp_tap)
);

lsq_ndx_t lsndx;
reg tlsndx;
always_ff @(posedge clk)
	lsndx <= lsq_head;
always_ff @(posedge clk)
	tlsndx <= lsndx != lsq_head;

always_ff @(posedge clk)
if (rst)
	store_opero <= {$bits(Qupls5_pkg::operand_t){1'b0}};
else begin
	if (!lsq[store_argC_id.row][store_argC_id.col].datav && lsq[store_argC_id.row][store_argC_id.col].v)
		store_opero <= store_opero1;
	// negative transition on datav means store is finished.
	if (tlsndx)
		store_opero <= {$bits(Qupls5_pkg::operand_t){1'b0}};
end

/*
	.arn(arn),
	.prnv(prnv),
	.rfo(rfo),
	.rfo_tag(rfo_tag),
	.val0(rfo_store_argC),
	.val1(),
	.val2(),
	.val0_tag(rfo_store_argC_tag),
	.val1_tag(),
	.val2_tag(),
	.aRn0(store_argC_aReg),
	.aRn1(8'd0),
	.aRn2(8'd0),
	.valid0_i(lsq[lsq_head.row][lsq_head.col].datav),
	.valid1_i(1'b1),
	.valid2_i(1'b1),
	.valid0_o(rfo_store_argC_valid),
	.valid1_o(),
	.valid2_o()
);
*/

// Compute which streams are in use, so that unused ones may be freed.
always_comb
begin
	used_streams = {XSTREAMS*THREADS{1'b0}};
	used_streams[0] = 1'b1;
	if (THREADS > 1) used_streams[XSTREAMS] = 1'b1;
	if (THREADS > 2) used_streams[XSTREAMS*2] = 1'b1;
	if (THREADS > 3) used_streams[XSTREAMS*3] = 1'b1;
	for (n40 = 0; n40 < ROB_ENTRIES; n40 = n40 + 1)
		used_streams[rob[n40].op.uop.stream.stream] = 1'b1;
	foreach(pg_ext.pr[n50]) begin
		used_streams[pg_ext.pr[n50].op.uop.stream.stream] = 1'b1;
		used_streams[pg_mot.pr[n50].op.uop.stream.stream] = 1'b1;
		used_streams[pg_dec.pr[n50].op.uop.stream.stream] = 1'b1;
		used_streams[pg_ren.pr[n50].op.uop.stream.stream] = 1'b1;
	end
	foreach (pcs[n40])
		used_streams[pcs[n40].stream[4:0]] = 1'b1;
end

// The outputs should always be qualified with fcu_branch_resolved.
// No condition here to prevent latches.
always_ff @(posedge clk)
	if (PERFORMANCE)
//	if (fcu_branch_resolved)
		tGetSkipList(fcu_rse.rndx, fcu_found_destination, fcu_skip_list, fcu_m1, fcu_dst);

reg resolved_takb;
always_ff @(posedge clk)
	resolved_takb <= fcu_branch_resolved && takb;

// ----------------------------------------------------------------------------
// fet/ext/dec/ren
// ----------------------------------------------------------------------------
// =============================================================================
// =============================================================================
// Clocked logic
// A lot of ROB updates in this logic.
// =============================================================================
// =============================================================================

always_ff @(posedge clk)
if (rst) begin
	rstcnt <= 10'd0;
end
else begin
	if (!rstcnt[9])
		rstcnt <= rstcnt + 2'd1;
end

// =============================================================================
// Pipeline group header updates.
// =============================================================================

reg [7:0] hwi_ndx;

always_ff @(posedge clk)
begin
	if (advance_pipeline_seg2) begin
		foreach (pgh[n55])
			pgh[n55].sn <= pgh[n55].sn - 1;
			// Enqeue the group header.
//			pgh[tails[0][5:2]] <= pg_ren.hdr;
			pgh[groupno] <= pg_ren.hdr;
			tEnqueGroupHdr(
				8'h7F,
				groupno,//tails[0],
				pg_ren
			);
	end

	// Set the checkpoint index in the PGH.	
	if (pgh_setcp) begin
		pgh[pgh_setcp_grp].cndx <= cndx;
		pgh[pgh_setcp_grp].cndxv <= VAL;
	end
	if (free_chkpt)
		pgh[freecp_grp].chkpt_freed <= TRUE;
		
end

// =============================================================================
// =============================================================================

always_ff @(posedge clk)
if (rst) begin
	tReset();
	sync_ndx = 6'd63;
	sync_ndxv = INV;
	fc_ndx = 6'd63;
	fc_ndxv = INV;
	lsq_cmd_ndx = 0;
end
else begin
	
	alloc_irq_stream <= FALSE;
	lsq_cmd_ndx = 8;
	foreach (lsq_cmd[n12])
		lsq_cmd[n12] <= {$bits(Qupls5_pkg::lsq_cmd_t){1'b0}};

	/*
	advance_msi <= FALSE;
	advance_irq_fifo <= FALSE;
	if (takb & ~takb1) begin	// edge on takb
		if (!irq_empty)
			advance_irq_fifo <= TRUE;
		else
			advance_msi <= TRUE;
	end
	*/
	if (cr0.ssm & advance_pipeline)
		ssm_flag <= TRUE;

	irq_wr_en <= FALSE;
	if (advance_pipeline && |irq_downcount)
		irq_downcount <= irq_downcount - 2'd1;

	// The reorder buffer is not updated with the argument values. This is done
	// just for debugging in SIM. All values come from the register file.
`ifndef SYNTHESIS
	if (xpipe0_available && sau0_issue) begin
		rob[xpipe_rse[0].rndx].argA <= xpipe_rse[0].arg[0].val;
		rob[xpipe_rse[0].rndx].argB <= xpipe_rse[0].arg[1].val;
		rob[xpipe_rse[0].rndx].argT <= xpipe_rse[0].arg[4].val;
	end
	if (Qupls5_pkg::NSAU > 1) begin
		if (xpipe1_available && sau1_rndxv && sau1_idle) begin
			rob[xpipe_rse[1].rndx].argA <= xpipe_rse[1].arg[0].val;
			rob[xpipe_rse[1].rndx].argB <= xpipe_rse[1].arg[1].val;
			rob[xpipe_rse[1].rndx].argT <= xpipe_rse[1].arg[4].val;
		end
	end
	if (Qupls5_pkg::NFPU > 0) begin
		if (fpu0_available && fpu0_rndxv && fpu0_idle) begin
			rob[fpu0_rndx].argA <= fpu0_rse.arg[0].val;
			rob[fpu0_rndx].argB <= fpu0_rse.arg[1].val;
			rob[fpu0_rndx].argT <= fpu0_rse.arg[4].val;
		end
	end
`endif

	set_pending_ipl <= FALSE;
	cpu_request_cancel <= {Qupls5_pkg::ROB_ENTRIES{1'b0}};
	sau0_done <= FALSE;
	sau1_done <= FALSE;
	if (fpu0_done1)
		fpu0_done1 <= FALSE;
	if (fpu1_done1)
		fpu1_done1 <= FALSE;
	// Fcu op may have been stomped on after issue, so check valid flag.
  if (~hirq) begin
  	if ((pe_allqd|allqd) && advance_pipeline)
  		excret <= FALSE;
	end
	sau0_stomp <= FALSE;
	sau1_stomp <= FALSE;
	fpu0_stomp <= FALSE;
	fpu1_stomp <= FALSE;
	dram0_stomp <= FALSE;
	dram1_stomp <= FALSE;

	// This test in sync with PC update
	if (!branchmiss && ihito && !hirq && ((pe_allqd|allqd) && advance_pipeline))
		brtgtv <= FALSE;	// PC has been updated

	load_lsq_argc <= FALSE;

	cmtav <= 4'd0;
	cmtaiv <= 4'd0;
	for (n12 = 0; n12 < 4; n12 = n12 + 1) begin
		cmtaa[n12] <= 8'd255;
		cmtap[n12] <= 10'd1023;
	end

// ----------------------------------------------------------------------------
// ENQUEUE
// ----------------------------------------------------------------------------

	// Do not queue while processing a branch miss. Once the queue has been
	// invalidated (state 2), quing new instructions can begin.
	// Only reset the tail if something was stomped on. It could be that there
	// are no valid instructions following the branch in the queue.
	if (branchmiss)// || (branch_state < Qupls5_pkg::BS_CAPTURE_MISSPC && !bs_idle_oh)) begin
		;
//		if (|robentry_stomp)
//			tails[0] <= stail;		// computed above
//	else
	if (advance_pipeline_seg2) begin
		//if (!stomp_que || stomp_quem) 
		begin
			// Decrement sequence numbers.
			foreach (rob[n12])
				rob[n12].op.uop.seqnum <= rob[n12].op.uop.seqnum - MWIDTH;

			// On a predicted taken branch the front end will continue to send
			// instructions to be queued, but they will be ignored as they are
			// treated as NOPs as the valid bit will not be set. They will however
			// occupy slots in the ROB. It takes extra logic to pack the ROB and
			// the logic budget is tight, so we do not bother. There should be
			// little impact on performance.
			// Important: use forward ordering on enqueue!
			for (n39 = 0; n39 < MWIDTH; n39 = n39 + 1) begin
				tEnque(n39,(8'h80|n39)-MWIDTH,groupno,pg_ren.pr[n39],pt_q[n39],tails[n39],pg_ren.flush,
					stomps[n39], ornops[n39], cndx_ren[n39], pcndx_ren, grplen[n39], last[n39], prn_ren);

				if (pg_ren.pr[n39].op.decbus.sync) begin
					sync_ndx = tails[n39];
					sync_ndxv = VAL;
				end
				if (pg_ren.pr[n39].op.decbus.fc) begin
					fc_ndx = tails[n39];
					fc_ndxv = VAL;
				end
			end

			groupno <= ((tails[0] + MWIDTH) % Qupls5_pkg::ROB_ENTRIES) / MWIDTH;//groupno + 2'd1;
//			if (groupno >= Qupls5_pkg::ROB_ENTRIES / MWIDTH - 1)
//				groupno <= 8'd0;
		end
	end

	// Set an interrupt occurring in the predicate shadow to return to the
	// branch destination. This is faster than trying to move the interrupt
	// to the next instruction.
	if (PERFORMANCE) begin
		if (resolved_takb) begin
			if (fcu_found_destination) begin
				foreach (rob[n3]) begin
					if (fcu_skip_list[n3])
						rob[n3].eip_offs <= fcu_misspc1;
				end
			end
		end
	end

// ----------------------------------------------------------------------------
// Dispatch
// The dispatchability of an instruction is pre-computed.
// ----------------------------------------------------------------------------
	// Set the predicate bits for an instruction. The instruction must be queued
	// already. An instruction is queued with its predicate bits set FALSE. If
	// there is no prior predicate then the flag is automatically set TRUE.
	if (FALSE) begin
		// Check each stream to see if all predicated instructions are done.
		foreach (pred_done[nn])
			if (pred_ins_done[nn]==8'hFF)
				pred_done[nn] <= TRUE;
		foreach (rob[nn]) begin
			// Predicate resolved?
			if (rob[nn].v && rob[nn].op.decbus.pred) begin
				if (rob[nn].out!=2'b00 && pred_done[rob[nn].op.uop.stream.stream]) begin
					pred_buf[rob[nn].op.uop.stream] <= value_zero;
					pred_done[rob[nn].op.uop.stream] <= FALSE;
					pred_ins_done[rob[nn].op.uop.stream] <= 8'd0;
				end
			end
			// Track which predicated instructions are done.
			if (rob[nn].v && rob[nn].done==2'b11)
				pred_ins_done[rob[nn].op.uop.stream][rob[nn].op.decbus.pred_no] <= TRUE;

			for (mm = 0; mm < 32; mm = mm + 1) begin
				// If predication is ignored for this instruction, mark valid and true.
				if (rob[nn].op.pred_mask[1:0]==2'b00) begin
					rob[nn].pred_bit <= TRUE;
					rob[nn].pred_bitv <= VAL;
				end
				else if (pred_done[rob[nn].op.uop.stream]==FALSE)
				case(pred_tf[rob[nn].op.uop.stream][mm])
				2'b00:	;	// predicate not resolved yet, leave alone.
				2'b11:	; // reserved, not used
				2'b10,2'b01:
					if (rob[nn].op.decbus.pred_no==mm) begin
						// If predication matches result, mark valid and true.
						if (rob[nn].op.pred_mask[1:0] == pred_tf[rob[nn].op.uop.stream][mm]) begin
							rob[nn].op.pred_mask[1:0] <= 2'b00;
							rob[nn].pred_bit <= TRUE;
							rob[nn].pred_bitv <= VAL;
						end
						// Otherwise, result not matched, instruction should not be executed.
						else begin
							rob[nn].pred_bit <= FALSE;
							rob[nn].pred_bitv <= VAL;
						end
					end
				endcase

			end
		end
		/*
		// Detect hardware fault if predicate is no longer active and there are
		// still outstanding ROB entries waiting for it to resolve.
		foreach (rob[nn]) begin
			for (mm = 0; mm < 32; mm = mm + 1) begin
				if (rob[nn].op.decbus.pred_no==mm && !pred_alloc_map[mm]) begin
					if (!rob[nn].pred_bitv) begin
						rob[nn].pred_bit <= 1'b0;
						rob[nn].pred_bitv <= VAL;
						if (!rob[nn].excv) begin
							rob[nn].exc <= Qupls5_pkg::FLT_PRED;
							rob[nn].excv <= VAL;
						end
					end
				end
			end
		end
		*/
	end

	// Compute dispatchability of instruction.
	// Stomped on instructions are dispatchable if they are not done yet. This
	// could be the case for copy targets which we want to be processed in a
	// pipeline.
	foreach (rob[nn])
		rob[nn].dispatchable <= 
			!rob_dispatched[nn] &&
			// Valid stream or stomped on
			(rob[nn].v || rob[nn].stomped) &&
			// not committed already
			rob[nn].cmt==2'b00 &&
			// must not be a capability instruction
			!rob[nn].op.decbus.expipe[6] &&
			// and not done already...
		  !(&rob[nn].done) &&
			// and not out already...
			!(|rob[nn].out) &&
			// and predicate is valid...
//			rob[nn].pred_bitv &&
			// and no sync dependency
			!rob[nn].sync_depv &&
			// and mem op is dispatchable
			(rob[nn].op.decbus.mem ? mem_dispatchable[nn] : TRUE) &&
			// if a store, then no previous flow control dependency
//			(rob[nn].op.decbus.store ? !rob[nn].fc_dep : TRUE) &&
			// if serializing the previous instruction must be done...
			(Qupls5_pkg::SERIALIZE ? &rob[(nn + Qupls5_pkg::ROB_ENTRIES-1)%Qupls5_pkg::ROB_ENTRIES].done || ~|rob[(nn + Qupls5_pkg::ROB_ENTRIES-1)%Qupls5_pkg::ROB_ENTRIES].v : TRUE) &&
			// A prefix prefix must be done
			(rob[(nn + Qupls5_pkg::ROB_ENTRIES - 1) % Qupls5_pkg::ROB_ENTRIES].op.decbus.pfx ? &rob[(nn + Qupls5_pkg::ROB_ENTRIES - 1) % Qupls5_pkg::ROB_ENTRIES].done : TRUE)
			;

	foreach (rob[nn])
		rob[nn].cap_dispatchable <= 
			!rob_cap_dispatched[nn] &&
			// Valid stream or stomped on
			(rob[nn].v || rob[nn].stomped) &&
			// not committed already
			rob[nn].cmt==2'b00 &&
			// must be a capability instruction
			rob[nn].op.decbus.expipe[6] &&
			// and not done already...
		  !(&rob[nn].done) &&
			// and not out already...
			!(|rob[nn].out) &&
			// and predicate is valid...
//			rob[nn].pred_bitv &&
			// and no sync dependency
			!rob[nn].sync_depv &&
			// and mem op is dispatchable
			(rob[nn].op.decbus.mem ? mem_dispatchable[nn] : TRUE) &&
			// if a store, then no previous flow control dependency
//			(rob[nn].op.decbus.cstore ? !rob[nn].fc_dep : TRUE) &&
			// if serializing the previous instruction must be done...
			(Qupls5_pkg::SERIALIZE ? &rob[(nn + ROB_ENTRIES-1)%ROB_ENTRIES].done || ~|rob[(nn + ROB_ENTRIES-1)%ROB_ENTRIES].v : TRUE) &&
			// A REXT prefix must be done
			(rob[(nn + ROB_ENTRIES - 1) % ROB_ENTRIES].op.decbus.pfx ? &rob[(nn + ROB_ENTRIES - 1) % ROB_ENTRIES].done : TRUE)
			;

	// Must delay an extra cycle for RL_STRATEGY(0). The dispatch needs a cycle to latch
	// into the reservation station.
	foreach (rob[nn])
		if (RL_STRATEGY==0) begin
			if (rob_dispatched[nn])//|rob_cap_dispatched[nn])
				rob[nn].out <= 2'b11;
//			if (rob_dispatched3[nn]|rob_cap_dispatched3[nn])
//				rob[nn].out[1] <= VAL;
		end
		else begin
			if (rob_dispatched[nn])//|rob_cap_dispatched[nn])
				rob[nn].out <= {2{VAL}};
		end

	foreach (rob[nn])
		if (rob_unimplemented[nn]) begin
			rob[nn].excv <= VAL;
			rob[nn].exc <= Qupls5_pkg::FLT_UNIMP;
			rob[nn].done <= 2'b11;
		end

	// If branch resolved, clear dependencies.
	foreach (rob[nn])
		if (stream_states[rob[nn].op.uop.stream]!=Qupls5_pkg::STR_UNKNOWN)
			rob[nn].fc_dep <= FALSE;


	// ----------------------------------------------------------------------------
	// XOP prefix - processed in extract stage
	// ----------------------------------------------------------------------------

	// ----------------------------------------------------------------------------
	// REXT Prefix
	// REXT physical registers will already have been looked up or assigned.
	// Copy the register specs to the micro-op following the REXT prefix then
	// mark the prefix done. This will most likely be immediately after the
	// following micro-op queues.
	// ----------------------------------------------------------------------------
	if (SUPPORT_REXT) begin
		foreach (rob[nn]) begin
			if (!(&rob[nn].done) &&			// not done
				rob[nn].op.decbus.rext		// and an extended register prefix
			) begin
				if (rob[(nn+1)%ROB_ENTRIES].v && rob[(nn+1)%ROB_ENTRIES].op.uop.seqnum == (rob[nn].op.uop.seqnum +1) % ROB_ENTRIES) begin	// valid and in sequence?
					rob[(nn+1)%ROB_ENTRIES].op.pRs4 <= rob[nn].op.pRs1;
					rob[(nn+1)%ROB_ENTRIES].op.Rs4z <= rob[nn].op.decbus.Rs1z;
//					rob[(nn+1)%ROB_ENTRIES].op.pRd2 <= rob[nn].op.pRd;
					rob[(nn+1)%ROB_ENTRIES].op.pDRM <= rob[nn].op.pRs2;
					rob[(nn+1)%ROB_ENTRIES].op.pRs4v <= VAL;
					rob[(nn+1)%ROB_ENTRIES].op.pRmv <= VAL;
					rob[nn].done <= 2'b11;
				end
				// The REXT was not followed by a valid instruction. Treat as a NOP.
				// Just mark it done. Note: the next instruction may not be queued yet,
				// so test for a following instruction before marking.
				else if (rob[(nn+1)%ROB_ENTRIES].v && rob[(nn + 1) % Qupls5_pkg::ROB_ENTRIES].op.uop.seqnum > rob[nn].op.uop.seqnum)
					rob[nn].done <= 2'b11;
			end
		end
	end


	// This is really a result of dispatch
	// Place up to two instructions into the load/store queue in order.	
/*
	if (lsq[lsq_tail0.row][0].v==INV && rob[agen0_id].out[0] && !rob[agen0_id].lsq && rob[agen0_id].op.decbus.mem && !rob[agen0_id].op.decbus.cpytgt ) begin	// Can an entry be queued?
		if (!fnIsInLSQ(agen0_id)) begin
			rob[agen0_id].lsq <= VAL;
			rob[agen0_id].lsqndx <= lsq_tail0;
		end
		if (LSQ2 && lsq[lsq_tail0.row][1].v==INV && rob[agen1_id].out[0] && !rob[agen1_id].lsq && rob[agen1_id].op.decbus.mem && !rob[agen1_id].op.decbus.cpytgt ) begin	// Can a second entry be queued?
			if (!fnIsInLSQ(agen1_id)) begin
				rob[agen1_id].lsq <= VAL;
				rob[agen1_id].lsqndx <= {lsq_tail0.row,1'b1};
			end
		end
	end
*/
	// There must be room in the queue.
	if (room_for_lsq_queue) begin
		// and agen dispatched
		if (agen0_idv &&
		// and the instruction is valid (double-check - it should be, it got dispatched)
		rob[agen0_id].v==VAL &&
		// and it is a memory op (double-check)
		rob[agen0_id].op.decbus.mem &&
		// double-check LSQ row must be invalid
		lsq[lsq_tail0.row][0].v==INV &&
		// and the instruction is out
		rob[agen0_id].out[0] &&
		// and the instruction is not done
		!(&rob[agen0_id].done) &&
		// and not stomping on the instruction
		!robentry_stomp[agen0_id] &&
		// and there is no entry assigned yet
		!rob[agen0_id].lsq &&
		// and it is not a copy-target
		!rob[agen0_id].op.decbus.cpytgt &&
		// and address is calculated
		agen0_adrv
		) begin
			if (!fnIsInLSQ(agen0_id)) begin
				rob[agen0_id].lsq <= VAL;
				rob[agen0_id].lsqndx <= lsq_tail0;
				tEnqueLSE(lsq_tail0, agen0_id, 4'd0, agen0_adr, agen0_rse.arg[2], agen0_rse.arg[2].v);
			end
		end
		// It is allowed to queue two
		if (Qupls5_pkg::LSQ2 && 
			// and agen dispatched
			agen1_idv && 
			// and the instruction is valid (double-check - it should be, it got dispatched)
			rob[agen1_id].v==VAL &&
			// and it is a memory op (double-check)
			rob[agen1_id].op.decbus.mem &&
			// double-check LSQ row must be invalid
			lsq[lsq_tail0.row][1].v==INV &&
			// and the instruction is out
			rob[agen1_id].out[0] &&
			// and the instruction is not done
			!(&rob[agen1_id].done) &&
			// and not stomping on the instruction
			!robentry_stomp[agen1_id] &&
			// and there is no entry assigned yet
			!rob[agen1_id].lsq &&
			// and it is not a copy-target
			!rob[agen1_id].op.decbus.cpytgt &&
			// address is valid
			agen1_adrv
		) begin
			if (!fnIsInLSQ(agen1_id)) begin
				rob[agen1_id].lsq <= VAL;
				rob[agen1_id].lsqndx <= {lsq_tail0.row,1'b1};
				tEnqueLSE({lsq_tail0.row,lsq_tail0.col|1}, agen1_id, 4'd1, agen1_adr, agen1_rse.arg[2], agen1_rse.arg[2].v);
//				lsq[lsq_tail0.row][0].sn <= 7'h7E;
			end
		end
	end


// ----------------------------------------------------------------------------
// Register file Read
// ----------------------------------------------------------------------------
	// For strategy zero, a group of registers to read is selected from the ROB.
	// The selected group of operands is marked as valid as thier values will
	// soon be read from the register file. The operand validation in the
	// reservation stations will detect when a register value is present and
	// hence also be marked valid in the reservation station. Once all the args
	// are valid the instruction can issue.
	// Argument valid indicators are tracked in two spots: the ROB and the RS.
		/*
		foreach (wp_tap[nn]) begin
			foreach (rob[n69]) begin
				if (rob[n69].v && &rob[n69].out) begin
					if (wp_tap[nn][0].pRn==rob[n69].op.pRs1 && wp_tap[nn][0].v)
						rob[n69].argA_v <= VAL;
					if (wp_tap[nn][1].pRn==rob[n69].op.pRs2 && wp_tap[nn][0].v)
						rob[n69].argB_v <= VAL;
					if (wp_tap[nn][2].pRn==rob[n69].op.pRs3 && wp_tap[nn][0].v)
						rob[n69].argC_v <= VAL;
					if (wp_tap[nn][3].pRn==rob[n69].op.pRs4 && wp_tap[nn][0].v)
						rob[n69].argD_v <= VAL;
					if (wp_tap[nn][4].pRn==rob[n69].op.pRd && wp_tap[nn][0].v)
						rob[n69].argT_v <= VAL;
					if (wp_tap[nn][5].pRn==rob[n69].op.pDRM && wp_tap[nn][0].v)
						rob[n69].argDRM_v <= VAL;
				end
			end
		end
		*/
		// If still looking for args when all the args have been marked valid,
		// then it is a hardware issue of some sort. Flag an exception and
		// try the lookups again. If there is still an issue then mark the
		// instruction done as well so the CPU can forge ahead.
		/*
		foreach(lfa2[nn]) begin
			if (lfa2[nn] && (
				rob[nn].argA_v & rob[nn].argB_v & rob[nn].argC_v &
				rob[nn].argD_v & rob[nn].argT_v & rob[nn].argDRM_v
			))
			begin
				rob[nn].excv <= VAL;
				rob[nn].exc <= Qupls5_pkg::FLT_RL;
				if (!rob[nn].excv) begin
					rob[nn].argA_v <= INV;
					rob[nn].argB_v <= INV;
					rob[nn].argC_v <= INV;
					rob[nn].argD_v <= INV;
					rob[nn].argT_v <= INV;
					rob[nn].argDRM_v <= INV;
				end
				else begin
					rob[nn].out <= 2'b00;
					rob[nn].done <= 2'b11;
				end
			end
			*/
			// If not looking for any args, but the ROB indicates that there
			// are args needed, then flag an exception.
			/*
			if (!lfa2[nn] && !(
				rob[nn].argA_v && rob[nn].argB_v && rob[nn].argC_v &&
				rob[nn].argD_v && rob[nn].argT_v && rob[nn].argDRM_v
			)) begin
				rob[nn].excv <= VAL;
				rob[nn].exc <= Qupls5_pkg::FLT_RL;
				rob[nn].out <= 2'b00;
				rob[nn].done <= 2'b11;
			end
			*/
//		end
//	end

// ----------------------------------------------------------------------------
// ISSUE
// - issue is handled in the reservation stations 
// ----------------------------------------------------------------------------
// determines what instructions are ready to go, then places them
// in the various ALU queues.  
// also invalidates instructions following a branch-miss BEQ or any JALR (STOMP logic)
//

	// It takes a clock cycle for the register to be read once it is known to be
	// valid. A flag, load_lsq_argc, is set to delay by a clock. This flag pulses
	// for only a single clock cycle.
	if (lsq[store_argC_id1.row][store_argC_id1.col].v==VAL && lsq[store_argC_id1.row][store_argC_id1.col].store && lsq[store_argC_id1.row][store_argC_id1.col].datav==INV) begin
		if (store_opero.v|rob[lsq[store_argC_id1.row][store_argC_id1.col].rndx].argC_v)//|store_argC_v)
			load_lsq_argc <= TRUE;
	end
	if (lsq[store_argC_id1.row][store_argC_id1.col].v==VAL && lsq[store_argC_id1.row][store_argC_id1.col].store && lsq[store_argC_id1.row][store_argC_id1.col].datav==INV) begin
	if (store_opero.v) begin //load_lsq_argc) begin//prnv[23]) begin
		$display("Qupls5: LSQ Rc=%h from r%d/%d", store_opero.val, lsq[store_argC_id1.row][store_argC_id1.col].aRc, lsq[store_argC_id1.row][store_argC_id1.col].pRc);
		lsq_cmd[2].cmd <= Qupls5_pkg::LSQ_CMD_SETRES;
		lsq_cmd[2].lndx <= {store_argC_id1.row,store_argC_id1.col};
		lsq_cmd[2].rndx <= 0;
		lsq_cmd[2].n <= 0;
		lsq_cmd[2].data <= store_opero.z ? value_zero : store_opero.val;//rfo_store_argC;
		lsq_cmd[2].flags <= store_opero.flags;//rfo_store_argC_flags;
		if (store_opero.v)
			lsq_cmd[2].datav <= VAL;//rfo_store_argC_valid;
//		lsq[store_argC_id1.row][store_argC_id1.col].res <= {rfo_store_argC_flags,rfo_store_argC};//prnv[23] ? rfo_store_argC : rob[lsq[store_argC_id1.row][store_argC_id1.col].rndx].argC;
//		lsq[store_argC_id1.row][store_argC_id1.col].flags <= rfo_store_argC_flags;
//		lsq[store_argC_id1.row][store_argC_id1.col].datav <= rfo_store_argC_valid;
	end
	end

//
// DATAINCOMING
//
// Once the operation is done, flag the ROB entry as done and mark the unit
// as idle. Record any exceptions that may have occurred.
//
	// Debug

	// Handle single-cycle ops
	// Whenever a result would be written, update the exception and done/out status.
	// Although no result may be written, the done/out status still needs to be set.
	if (Qupls5_pkg::SUPPORT_XPIPE0)
		tSetROBDone(xpipe_rseo[0],FALSE, xpipe_res[0]);
	if (Qupls5_pkg::SUPPORT_XPIPE1)
		tSetROBDone(xpipe_rseo[1],FALSE, xpipe_res[1]);
	if (Qupls5_pkg::SUPPORT_XPIPE2)
		tSetROBDone(xpipe_rseo[2],FALSE, xpipe_res[2]);
	if (Qupls5_pkg::SUPPORT_XPIPE3)
		tSetROBDone(xpipe_rseo[3],FALSE, xpipe_res[3]);
	if (Qupls5_pkg::SUPPORT_XPIPE4 & xpipe4_done)
		tSetROBDone(xpipe_rseo[4],FALSE, xpipe_res[4]);
	if (Qupls5_pkg::SUPPORT_XPIPE5 & xpipe5_done)
		tSetROBDone(xpipe_rseo[5],FALSE, xpipe_res[5]);
	if (Qupls5_pkg::SUPPORT_CAPABILITIES)
		tSetROBDone(cap_xpipe_rseo,FALSE, 64'd0);

	// Set done status for delayed write.
	for (nn = 0; nn < NREG_WPORTS; nn = nn + 1)
		if (pending_done[wrport0_rndxd[nn]] && |wrport0_wed[nn] && rob[wrport0_rndxd[nn]].out==2'b11 && wrport0_vd[nn]) begin
			rob[wrport0_rndxd[nn]].done <= 2'b11;
			rob[wrport0_rndxd[nn]].out <= 2'b00;
			pending_done[wrport0_rndxd[nn]] <= FALSE;
		end

	if (fcu_rse.v)
		fcu_state1 <= VAL;

	// Causes issues vvv
	// If the operation is not multi-cycle assume it will complete within one
	// clock cycle, in which case the ALU is still idle. This allows back-to-back
	// issue of ALU operations to the ALU.

	// If data for stomped instruction, ignore
	// dram_vn will be false for stomped data
	if (Qupls5_pkg::SUPPORT_MEM4) begin
		if (dram0_done && rob[ dram0_work.rndx ].v && dram0_work.rndxv)
			tSetROBMemDone(6, dram0_work,dram0_oper,dram0_oper.exc,dram0_oper.state);
	end
	
	if (Qupls5_pkg::SUPPORT_MEM5) begin
		if (dram1_done && rob[ dram1_work.rndx ].v && dram1_work.rndxv)
			tSetROBMemDone(7, dram1_work,dram1_oper,dram1_oper.exc,dram1_oper.state);
	end

	// Store TLB translation in LSQ
	// If there is a TLB miss it could be a number of cycles before output
	// becomes valid.
	if (tlb0_v && rob[agen0_rse.rndx].v &&
		!rob[agen0_rse.rndx].done[0] &&
		rob[agen0_rse.rndx].op.decbus.mem &&
		agen0_rse.v) begin
		if (agen0_rse.excv) begin
			rob[agen0_rse.rndx].exc <= agen0_rse.exc;
			rob[agen0_rse.rndx].excv <= VAL;
			rob[agen0_rse.rndx].done <= 2'b11;
			rob[agen0_rse.rndx].out[0] <= 1'b0;
		end
		else if (|pg_fault && pg_faultq==2'd1) begin
			if (!rob[agen0_rse.rndx].excv) begin
				rob[agen0_rse.rndx].exc <= Qupls5_pkg::FLT_PAGE;
				rob[agen0_rse.rndx].excv <= TRUE;
			end
			rob[agen0_rse.rndx].done <= 2'b11;
			rob[agen0_rse.rndx].out[0] <= 1'b0;
		end
		if (rob[agen0_id].op.decbus.bstore) begin
			/*
			beb[1] <= beb[0];
			beb[2] <= beb[1];
			beb[3] <= beb[2];
			beb[0].v <= VAL;
			beb[0].nstate <= 2'd0;
			beb[0].state <= 2'd0;
			beb[0].pc <= rob[agen0_id].pc;
			beb[0].mcip <= rob[agen0_id].mcip;
			beb[0].op <= rob[agen0_id].op;
			beb[0].op.decbus <= rob[agen0_id].op.decbus;
			beb[0].excv <= rob[agen0_id].excv;
			beb[0].argA <= agen0_argA;
			beb[0].argB <= agen0_argB;
			beb[0].argM <= agen0_argM;
			beb[0].pRc <= agen0_pRc;
			beb[0].argC_v <= rob[agen0_id].argC_v;
			beb[0].cndx <= rob[agen0_id].cndx;
			beb[0].done <= FALSE;
			*/
			rob[agen0_id].done <= {VAL,VAL};
			rob[agen0_id].out[0] <= {INV,INV};
//			agen0_idv <= INV;
		end
		if (rob[agen0_rse.rndx].lsq) begin
			rob[agen0_rse.rndx].done[0] <= 1'b1;
			rob[agen0_rse.rndx].out[0] <= 1'b0;
			tSetLSQ(4, agen0_rse.rndx, tlb0_res);
		end
	end

	/*
	if (beb_issue[beb_ndx]) begin
		if (beb_buf.argC==64'd0) begin
			beb_buf.done <= TRUE;
			beb_buf.v <= INV;
			beb_status[beb_buf.handle][0] <= 1'b0;
			beb_status[beb_buf.handle][1] <= 1'b0;
		end
		if (beb_buf.state==beb_buf.nstate) begin
			beb_buf.argC <= beb_buf.argC - 2'd1;
			beb_buf.argA <= beb_buf.argA + {{57{beb_buf.op.ins[41]}},beb_buf.op.ins[63:57]};
			if (!beb_buf.decbus.bstore)
				beb_buf.argB <= beb_buf.argB + {{57{beb_buf.op.ins[47]}},beb_buf.op.ins[63:57]};
		end
		if (beb_buf.nstate > 2'd0) begin
			beb_buf.state <= beb_buf.state + 2'd1;
			if (beb_buf.state==beb_buf.nstate-1)
				beb_buf.state <= 2'd0;
		end
	end
	*/

	if (Qupls5_pkg::SUPPORT_MEM5) begin
		if (tlb1_v && agen1_rse.v) begin
			if (agen1_rse.excv) begin
				rob[agen1_rse.rndx].exc <= agen1_rse.exc;
				rob[agen1_rse.rndx].excv <= VAL;
				rob[agen1_rse.rndx].done <= 2'b11;
				rob[agen1_rse.rndx].out[0] <= 1'b0;
			end
			else if (|pg_fault && pg_faultq==2'd2) begin
				if (!rob[agen1_rse.rndx].excv) begin
					rob[agen1_rse.rndx].exc <= Qupls5_pkg::FLT_PAGE;
					rob[agen1_rse.rndx].excv <= TRUE;
				end
				rob[agen1_rse.rndx].done <= 2'b11;
				rob[agen1_rse.rndx].out[0] <= 1'b0;
			end
			if (rob[agen1_rse.rndx].lsq && !rob[agen1_rse.rndx].done[0]) begin
				rob[agen1_rse.rndx].done[0] <= 1'b1;
				rob[agen1_rse.rndx].out[0] <= 1'b0;
				tSetLSQ(5, agen1_rse.rndx, tlb1_res);
			end
		end
	end

	// Set LSQ register C, it may be waiting for data. Not strictly needed as
	// rf_oper will also supply the 'C' operand.
	if (PERFORMANCE) begin
	  for (n3 = 0; n3 < Qupls5_pkg::LSQ_ENTRIES; n3 = n3 + 1) begin
	  	for (n12 = 0; n12 < Qupls5_pkg::NDATA_PORTS; n12 = n12 + 1) begin
		  	if (lsq[n3][n12].v==VAL && lsq[n3][n12].datav==INV && lsq[n3][n12].store) begin
		  		// Make the store data value available one cycle earlier than can be 
		  		// read from the register file.
		  		foreach (wrport0_v[n45]) begin
			  		if (lsq[n3][n12].datav==INV && lsq[n3][n12].pRc==wrport0_Rt[n45] && wrport0_v[n45]==VAL) begin
			  			$display("Qupls5: LSQ bypass from wrport0=%h r%d", wrport0_res[n45], wrport0_Rt[n45]);
							lsq_cmd[3].cmd <= Qupls5_pkg::LSQ_CMD_SETRES;
							lsq_cmd[3].lndx <= {n3,n12[0]};
							lsq_cmd[3].rndx <= 0;
							lsq_cmd[3].n <= 0;
							lsq_cmd[3].data <= wrport0_res[n45];
							lsq_cmd[3].flags <= wrport0_tag[n45];
							lsq_cmd[3].datav <= VAL;
			  		end
		  		end
		  	end
	  	end
	  end
	end
  
  // Set the arg field in the ROB for CSR type instructions.
  // If there are multiple CSR instructions updating then the updates will not
  // be correct as this just uses a priority selector to select which update
  // gets done. CSR updates should be followed by a sync instruction to 
  // ensure they are the only one doing an update.
	casez({
		rob[xpipe_rseo[0].rndx].v && !rob[xpipe_rseo[0].rndx].stomped,
		rob[xpipe_rseo[0].rndx].op.uop.opcode==Qupls5_pkg::OP_CSR,
		rob[xpipe_rseo[0].rndx].op.uop.op3[2],
		rob[xpipe_rseo[0].rndx].op.uop.Rs2==9'd0,
		rob[xpipe_rseo[1].rndx].v && !rob[xpipe_rseo[1].rndx].stomped,
		rob[xpipe_rseo[1].rndx].op.uop.opcode==Qupls5_pkg::OP_CSR,
		rob[xpipe_rseo[1].rndx].op.uop.op3[2],
		rob[xpipe_rseo[1].rndx].op.uop.Rs2==9'd0,
		rob[xpipe_rseo[6].rndx].v && !rob[cap_xpipe_rseo.rndx].stomped && SUPPORT_CAPABILITIES,
		rob[cap_xpipe_rseo.rndx].op.uop.opcode==Qupls5_pkg::OP_CSR,
		rob[cap_xpipe_rseo.rndx].op.uop.op3[2],
		rob[cap_xpipe_rseo.rndx].op.uop.Rs2==9'd1
	})
	12'b1101????????:	rob[xpipe_rseo[0].rndx].arg <= xpipe_res[0];
	12'b111?????????:	rob[xpipe_rseo[0].rndx].arg <= xpipe_res[0];
	12'b?0??1101????:	rob[xpipe_rseo[1].rndx].arg <= xpipe_res[1];
	12'b?0??111?????:	rob[xpipe_rseo[1].rndx].arg <= xpipe_res[1];
	12'b?0???0??1101: rob[cap_xpipe_rseo.rndx].arg <= cap_xpipe_res;
	default:	;
	endcase

// -----------------------------------------------------------------------------
// MEMORY
// -----------------------------------------------------------------------------
// update the memory queues and put data out on bus if appropriate
//
	// Bus timeout logic.
	// If the memory access has taken too long, then it is retried. This applies
	// mainly to loads as stores will ack right away. Bit 8 of the counter is
	// used to indicate a retry so 256 clocks need to pass. Four retries are
	// allowed for by testing bit 10 of the counter. If the bus still has not
	// responded after 1024 clock cycles then a bus error exception is noted.

	if (Qupls5_pkg::SUPPORT_BUS_TO) begin
	
	// Bus timeout logic
	// Reset out to trigger another access
		if (Qupls5_pkg::SUPPORT_MEM4) begin
			if (dram0_work.tocnt[10]) begin
				tSetROBMemDone(6, dram0_work,dram0_oper,Qupls5_pkg::FLT_BERR,2'b11);
				$display("Q+ set dram0_work.rndxv=INV at timeout");
				//lsq[rob[dram0_work.rndx].lsqndx.row][rob[dram0_work.rndx].lsqndx.col].v <= INV;
			end
			else if (dram0_work.tocnt[8])
				rob[dram0_work.rndx].out <= {INV,INV};
		end

		if (Qupls5_pkg::SUPPORT_MEM5) begin
			if (dram1_work.tocnt[10])
				tSetROBMemDone(7, dram1_work,dram1_oper,Qupls5_pkg::FLT_BERR,2'b11);
			else if (dram1_work.tocnt[8])
				rob[dram1_work.rndx].out <= {INV,INV};
		end
	end

	// Take requests that are ready and put them into DRAM slots


	// For unaligned accesses the instruction will issue again. Unfortunately
	// the address will be calculated again in the ALU, and it will be incorrect
	// as it would be using the previous address in the calc. Fortunately the
	// correct address is already available for the second bus cycle in the
	// dramN_addr var. We can tell when to use it by the setting of the more
	// flag.
	

	if (lsq[mem0_lsndx.row][mem0_lsndx.col].v2p && lsq[mem0_lsndx.row][mem0_lsndx.col].v)
		;
  else if (dram0 == Qupls5_pkg::DRAMSLOT_AVAIL && mem0_lsndxv && !robentry_stomp[lsq[mem0_lsndx.row][mem0_lsndx.col].rndx] && !dram0_work.rndxv && !dram0_idv2) begin
		rob[lsq[mem0_lsndx.row][mem0_lsndx.col].rndx].out <= {VAL,VAL};
		dram0_stomp <= FALSE;
	end

  if (Qupls5_pkg::NDATA_PORTS > 1) begin
	  if (dram1 == Qupls5_pkg::DRAMSLOT_AVAIL && Qupls5_pkg::NDATA_PORTS > 1 && mem1_lsndxv && !robentry_stomp[lsq[mem1_lsndx.row][mem1_lsndx.col].rndx]) begin
			rob[lsq[mem1_lsndx.row][mem1_lsndx.col].rndx].out	<= {VAL,VAL};
			dram1_stomp <= FALSE;
		end
	end
 
  foreach (robentry_stomp[n3]) begin
		if (robentry_stomp[n3] && rob[n3].lsqndx==mem0_lsndx && lsq[mem0_lsndx.row][mem0_lsndx.col].v)
			dram0_stomp <= TRUE;
//		if (!rob[n3].lsq && dram0_work.rndx==n3 && dram0_work.rndxv) begin
//			dram0_stomp <= TRUE;
//		end
		if (Qupls5_pkg::NDATA_PORTS > 1) begin
			if (robentry_stomp[n3] && rob[n3].lsqndx==mem1_lsndx && lsq[mem1_lsndx.row][mem1_lsndx.col].v)
				dram1_stomp <= TRUE;
//			if (!rob[n3].lsq && dram1_work.rndx==n3 && dram1_work.rndxv) begin
//				dram1_stomp <= TRUE;
//			end
		end
	end


// ----------------------------------------------------------------------------
// COMMIT
// ----------------------------------------------------------------------------
//
// Only the first oddball instruction is allowed to commit.
// Only the first exception is processed.
// Trigger page walk TLB update for outstanding agen request. Must be done when
// the instruction is at the commit stage to mitigate Spectre attacks.
// Clear the sync dependencies for any instructions dependent on a sync.
	begin
		for (n46 = 0; n46 < ROB_ENTRIES; n46 = n46 + 1) begin
			if (rob[n46].cmt==2'b01) begin
				tCmt(0,n46);
				
				if ((!rob[n46].op.uop.dst || rob[n46].op.decbus.Rd != rob[(n46+1)%ROB_ENTRIES].op.decbus.Rd || !rob[(n46+1)%ROB_ENTRIES].op.uop.dst || rob[n46].op.decbus.move) &&
					(rob[(n46+1)%ROB_ENTRIES].cmt==2'b01)) begin
					tCmt(1,(n46+1)%ROB_ENTRIES);
					/*
					if (
						(!rob[n46].op.uop.dst || rob[n46].op.decbus.Rd != rob[(n46+1)%ROB_ENTRIES].op.decbus.Rd || !rob[(n46+1)%ROB_ENTRIES].op.uop.dst || rob[n46].op.decbus.move) && 
						(!rob[n46].op.uop.dst || rob[n46].op.decbus.Rd != rob[(n46+2)%ROB_ENTRIES].op.decbus.Rd || !rob[(n46+2)%ROB_ENTRIES].op.uop.dst || rob[n46].op.decbus.move) && 
						(!rob[(n46+1)%ROB_ENTRIES].op.uop.dst || rob[(n46+1)%ROB_ENTRIES].op.decbus.Rd != rob[(n46+2)%ROB_ENTRIES].op.decbus.Rd || !rob[(n46+2)%ROB_ENTRIES].op.uop.dst || rob[(n46+1)%ROB_ENTRIES].op.decbus.move) && 
						(rob[(n46+2)%ROB_ENTRIES].cmt==2'b01)) begin
						tCmt(2,(n46+2)%ROB_ENTRIES);
						if (
							(!rob[n46].op.uop.dst || rob[n46].op.decbus.Rd != rob[(n46+1)%ROB_ENTRIES].op.decbus.Rd || !rob[(n46+1)%ROB_ENTRIES].op.uop.dst || rob[n46].op.decbus.move) && 
							(!rob[n46].op.uop.dst || rob[n46].op.decbus.Rd != rob[(n46+2)%ROB_ENTRIES].op.decbus.Rd || !rob[(n46+2)%ROB_ENTRIES].op.uop.dst || rob[n46].op.decbus.move) && 
							(!rob[n46].op.uop.dst || rob[n46].op.decbus.Rd != rob[(n46+3)%ROB_ENTRIES].op.decbus.Rd || !rob[(n46+3)%ROB_ENTRIES].op.uop.dst || rob[n46].op.decbus.move) && 
							(!rob[(n46+1)%ROB_ENTRIES].op.uop.dst || rob[(n46+1)%ROB_ENTRIES].op.decbus.Rd != rob[(n46+2)%ROB_ENTRIES].op.decbus.Rd || !rob[(n46+2)%ROB_ENTRIES].op.uop.dst || rob[(n46+1)%ROB_ENTRIES].op.decbus.move) && 
							(!rob[(n46+1)%ROB_ENTRIES].op.uop.dst || rob[(n46+1)%ROB_ENTRIES].op.decbus.Rd != rob[(n46+3)%ROB_ENTRIES].op.decbus.Rd || !rob[(n46+3)%ROB_ENTRIES].op.uop.dst || rob[(n46+1)%ROB_ENTRIES].op.decbus.move) && 
							(!rob[(n46+2)%ROB_ENTRIES].op.uop.dst || rob[(n46+2)%ROB_ENTRIES].op.decbus.Rd != rob[(n46+3)%ROB_ENTRIES].op.decbus.Rd || !rob[(n46+3)%ROB_ENTRIES].op.uop.dst || rob[(n46+2)%ROB_ENTRIES].op.decbus.move) && 
							(rob[(n46+3)%ROB_ENTRIES].cmt==2'b01))
							tCmt(3,(n46+3)%ROB_ENTRIES);
					end
					*/
				end
				break;
			end
		end
	end

	foreach (rob[nn])
		if (rob[nn].cmt==2'b11) begin
			rob[nn].cmt <= 2'b00;
			rob[nn].stomped <= FALSE;
			rob[nn].v <= INV;
			rob[nn].done <= {INV,INV};
			rob[nn].out <= {INV,INV};
		end

	if (!htcolls) begin
		// This commit_id and commit_idv used only to update the MMU for TLB access.
		commit0_id <= head[0];
		commit1_id <= head[1];
		commit2_id <= head[2];
		commit3_id <= head[3];
		commit0_idv <= cmttlb[0];
		commit1_idv <= cmttlb[1];
		commit2_idv <= cmttlb[2];
		commit3_idv <= cmttlb[3];
	end
	if (do_commit) begin
		commit_pc0 <= rob[head[0]].op.uop.ip;
		commit_pc1 <= rob[head[1]].op.uop.ip;
		commit_pc2 <= rob[head[2]].op.uop.ip;
		commit_pc3 <= rob[head[3]].op.uop.ip;
		commit_brtgt0 <= rob[head[0]].brtgt;
		commit_brtgt1 <= rob[head[1]].brtgt;
		commit_brtgt2 <= rob[head[2]].brtgt;
		commit_brtgt3 <= rob[head[3]].brtgt;
		commit_takb0 <= rob[head[0]].takb & rob[head[0]].op.decbus.br;
		commit_takb1 <= rob[head[1]].takb & rob[head[1]].op.decbus.br;
		commit_takb2 <= rob[head[2]].takb & rob[head[2]].op.decbus.br;
		commit_takb3 <= rob[head[3]].takb & rob[head[3]].op.decbus.br;
		commit_br0 <= rob[head[0]].op.decbus.br && !rob[head[0]].stomped;
		commit_br1 <= rob[head[1]].op.decbus.br && !rob[head[1]].stomped && cmtcnt > 3'd1;
		commit_br2 <= rob[head[2]].op.decbus.br && !rob[head[2]].stomped && cmtcnt > 3'd2;
		commit_br3 <= rob[head[3]].op.decbus.br && !rob[head[3]].stomped && cmtcnt > 3'd3;
		commit_ret0 = (rob[head[0]].op.decbus.ret|rob[head[0]].op.decbus.eret) && !rob[head[0]].stomped;
		commit_ret1 = (rob[head[1]].op.decbus.ret|rob[head[1]].op.decbus.eret) && !rob[head[1]].stomped && cmtcnt > 3'd1;
		commit_ret2 = (rob[head[2]].op.decbus.ret|rob[head[2]].op.decbus.eret) && !rob[head[2]].stomped && cmtcnt > 3'd2;
		commit_ret3 = (rob[head[3]].op.decbus.ret|rob[head[3]].op.decbus.eret) && !rob[head[3]].stomped && cmtcnt > 3'd3;
		commit_call0 = (rob[head[0]].op.decbus.bsr|rob[head[0]].op.decbus.jsr && !rob[head[0]].op.decbus.Rdz) && !rob[head[0]].stomped;
		commit_call1 = (rob[head[1]].op.decbus.bsr|rob[head[1]].op.decbus.jsr) && !rob[head[0]].op.decbus.Rdz && !rob[head[1]].stomped && cmtcnt > 3'd1;
		commit_call2 = (rob[head[2]].op.decbus.bsr|rob[head[2]].op.decbus.jsr) && !rob[head[0]].op.decbus.Rdz && !rob[head[2]].stomped && cmtcnt > 3'd2;
		commit_call3 = (rob[head[3]].op.decbus.bsr|rob[head[3]].op.decbus.jsr) && !rob[head[0]].op.decbus.Rdz && !rob[head[3]].stomped && cmtcnt > 3'd3;
		commit_jmp0 = (rob[head[0]].op.decbus.bsr|rob[head[0]].op.decbus.jsr) && rob[head[0]].op.decbus.Rdz && !rob[head[0]].stomped;
		commit_jmp1 = (rob[head[1]].op.decbus.bsr|rob[head[1]].op.decbus.jsr) && rob[head[0]].op.decbus.Rdz && !rob[head[1]].stomped && cmtcnt > 3'd1;
		commit_jmp2 = (rob[head[2]].op.decbus.bsr|rob[head[2]].op.decbus.jsr) && rob[head[0]].op.decbus.Rdz && !rob[head[2]].stomped && cmtcnt > 3'd2;
		commit_jmp3 = (rob[head[3]].op.decbus.bsr|rob[head[3]].op.decbus.jsr) && rob[head[0]].op.decbus.Rdz && !rob[head[3]].stomped && cmtcnt > 3'd3;
		commit_grp0 = rob[head[0]].wh;
		commit_grp1 = rob[head[1]].wh;
		commit_grp2 = rob[head[2]].wh;
		commit_grp3 = rob[head[3]].wh;

//		group_len <= group_len - 1;
		tCommits(8, head[0]);
		if (rob[head[0]].flush) begin
			cp_stall <= 1'b1;
			flush_pipeline <= 1'b0;
		end
		if (cmtcnt > 3'd1) begin
			tCommits(9, head[1]);
//			group_len <= group_len - 2;
		end
		if (cmtcnt > 3'd2) begin
			tCommits(10, head[2]);
//			group_len <= group_len - 3;
		end
		if (cmtcnt > 3'd3) begin
			tCommits(11, head[3]);
//			group_len <= group_len - 4;
		end
		if (FALSE) begin
			if (cmtcnt > 3'd4) begin
				tCommits(12, head[4]);
	//			group_len <= group_len - 5;
			end
			if (cmtcnt > 3'd5) begin
				tCommits(13, head[5]);
	//			group_len <= group_len - 6;
			end
		end
//		if (group_len <= 0)
//			group_len <= rob[head[0]].group_len;
		// Commit oddball instructions
		if ((rob[head[0]].op.decbus.oddball && !rob[head[0]].excv) || rob[head[0]].op.hwi)
			tOddballCommit(rob[head[0]].v, head[0]);
		else if ((rob[head[1]].op.decbus.oddball && !rob[head[1]].excv && cmtcnt > 3'd1) || rob[head[1]].op.hwi)
			tOddballCommit(rob[head[1]].v, head[1]);
		else if ((rob[head[2]].op.decbus.oddball && !rob[head[2]].excv && cmtcnt > 3'd2) || rob[head[2]].op.hwi)
			tOddballCommit(rob[head[2]].v, head[2]);
		else if ((rob[head[3]].op.decbus.oddball && !rob[head[3]].excv && cmtcnt > 3'd3) || rob[head[3]].op.hwi)
			tOddballCommit(rob[head[3]].v, head[3]);
		// Trigger exception processing for last instruction in group.
		if (rob[head[0]].excv && rob[head[0]].v)
//			err_mask[head[0]] <= 1'b1;
//			if (rob[head[0]].last)
			tProcessExc(head[0],rob[head[0]].op.uop.ip,rob[head[0]].op.uop.num);
		else if (rob[head[1]].excv && cmtcnt > 3'd1 && rob[head[1]].v)
			tProcessExc(head[1],rob[head[1]].op.uop.ip,rob[head[1]].op.uop.num);
		else if (rob[head[2]].excv && cmtcnt > 3'd2 && rob[head[2]].v)
			tProcessExc(head[2],rob[head[2]].op.uop.ip,rob[head[2]].op.uop.num);
		else if (rob[head[3]].excv && cmtcnt > 3'd3 && rob[head[3]].v)
			tProcessExc(head[3],rob[head[3]].op.uop.ip,rob[head[3]].op.uop.num);
			
		if (rob[head[0]].op.ssm)
			tProcessExc(head[0],Qupls5_pkg::SSM_DEBUG ? rob[head[0]].op.uop.ip : rob[head[0]].op.hwipc,rob[head[0]].op.uop.num);

		/*
		if (FALSE) begin
			if (rob[head[0]].op.decbus.sync)
				tZeroSyncDep(rob[head[0]].sync_no);
			if (rob[head[1]].op.decbus.sync)
				tZeroSyncDep(rob[head[1]].sync_no);
			if (rob[head[2]].op.decbus.sync)
				tZeroSyncDep(rob[head[2]].sync_no);
			if (rob[head[3]].op.decbus.sync)
				tZeroSyncDep(rob[head[3]].sync_no);
			if (rob[head[0]].op.decbus.fc)
				tZeroFcDep(rob[head[0]].fc_no);
			if (rob[head[1]].op.decbus.fc)
				tZeroFcDep(rob[head[1]].fc_no);
			if (rob[head[2]].op.decbus.fc)
				tZeroFcDep(rob[head[2]].fc_no);
			if (rob[head[3]].op.decbus.fc)
				tZeroFcDep(rob[head[3]].fc_no);
		end
		*/
		if (SUPPORT_PRED) begin
			if (rob[head[0]].op.decbus.pred) begin
				pred_tf[rob[head[0]].op.uop.stream][rob[head[0]].op.decbus.pred_no] <= 2'b00;
				pred_alloc_map[rob[head[0]].op.decbus.pred_no] <= 1'b0;
			end
			if (rob[head[1]].op.decbus.pred && cmtcnt > 3'd1) begin
				pred_tf[rob[head[1]].op.uop.stream][rob[head[1]].op.decbus.pred_no] <= 2'b00;
				pred_alloc_map[rob[head[1]].op.decbus.pred_no] <= 1'b0;
			end
			if (rob[head[2]].op.decbus.pred && cmtcnt > 3'd2) begin
				pred_tf[rob[head[2]].op.uop.stream][rob[head[2]].op.decbus.pred_no] <= 2'b00;
				pred_alloc_map[rob[head[2]].op.decbus.pred_no] <= 1'b0;
			end
			if (rob[head[3]].op.decbus.pred && cmtcnt > 3'd3) begin
				pred_tf[rob[head[3]].op.uop.stream][rob[head[3]].op.decbus.pred_no] <= 2'b00;
				pred_alloc_map[rob[head[3]].op.decbus.pred_no] <= 1'b0;
			end
			if (rob[head[4]].op.decbus.pred && cmtcnt > 3'd4) begin
				pred_tf[rob[head[4]].op.uop.stream][rob[head[4]].op.decbus.pred_no] <= 2'b00;
				pred_alloc_map[rob[head[4]].op.decbus.pred_no] <= 1'b0;
			end
			if (rob[head[5]].op.decbus.pred && cmtcnt > 3'd5) begin
				pred_tf[rob[head[5]].op.uop.stream][rob[head[5]].op.decbus.pred_no] <= 2'b00;
				pred_alloc_map[rob[head[5]].op.decbus.pred_no] <= 1'b0;
			end
		end
	end

	// ToDo: fix LSQ head update.
	if (lsq[lsq_head.row][lsq_head.col].v==INV && lsq_head != lsq_tail)
		lsq_head.row <= lsq_head.row + 1;

	if (Qupls5_pkg::SUPPORT_QUAD_PRECISION) begin
		tCheckQFExtDone(head[0]);	
		tCheckQFExtDone(head[1]);	
		tCheckQFExtDone(head[2]);	
		tCheckQFExtDone(head[3]);	
	end

	// Ivalidate load / store queue entries.	
	// This does just one per clock cycle.
	foreach (rob[nn]) begin
		if (rob[nn].lsq) begin
			if (&rob[nn].done) begin
				tInvalidateLSQ(14, nn, FALSE, FALSE, rob[nn].load_data);
				break;
			end
		end
	end

	// There is a bypassing issue in the RAT, where a register is being marked
	// valid at the same time an instruction is queuing that uses the register.
	// The fact the register is going to be valid gets missed, then the
	// instruction hangs the machine waiting for the argument to become valid.
	// So, for now, if an instruction makes it to the commit stage and there
	// seems to be no way for its arguments to be marked valid, then the args
	// are marked valid here. It prevents the machine from locking up.
`ifndef SYNTHESIS	
	if (FALSE) begin
		if (rob[head[0]].v) begin
			if (!rob[head[0]].argA_v && !fnFindSource(head[0], rob[head[0]].op.decbus.Rs1)) begin
				rob[head[0]].argA_v <= VAL;
				tAllArgsValid(head[0], VAL, INV, INV, INV, INV);
				$display("Qupls5: rob[%d]: argument A not possible to validate.", head[0]);
			end		
			if (!rob[head[0]].argB_v && !fnFindSource(head[0], rob[head[0]].op.decbus.Rs2)) begin
				$display("Qupls5: rob[%d]: argument B not possible to validate.", head[0]);
				rob[head[0]].argB_v <= VAL;
				tAllArgsValid(head[0], INV, VAL, INV, INV, INV);
			end		
			if (!rob[head[0]].argC_v && !fnFindSource(head[0], rob[head[0]].op.decbus.Rs3)) begin
				$display("Qupls5: rob[%d]: argument C not possible to validate.", head[0]);
				rob[head[0]].argC_v <= VAL;
				tAllArgsValid(head[0], INV, INV, VAL, INV, INV);
			end		
			if (!rob[head[0]].argD_v && !fnFindSource(head[0], rob[head[0]].op.decbus.Rs4)) begin
				$display("Qupls5: rob[%d]: argument D not possible to validate.", head[0]);
				rob[head[0]].argD_v <= VAL;
				tAllArgsValid(head[0], INV, INV, INV, VAL, INV);
			end		
			if (!rob[head[0]].argT_v) begin
				if (!fnFindSource(head[0], rob[head[0]].op.decbus.Rd)) begin
					$display("Qupls5: rob[%d]: destination T not possible to validate.", head[0]);
					rob[head[0]].argT_v <= VAL;
					tAllArgsValid(head[0], INV, INV, INV, INV, VAL);
				end
			end
		end
	end
`endif
	
	// Set the predicate bits for an instruction. The instruction must be queued
	// already. An instruction is queued with its predicate bits set FALSE. If
	// there is no prior predicate then the flag is automatically set TRUE.
	if (SUPPORT_PRED) begin
		foreach (rob[nn]) begin
			for (mm = 0; mm < 32; mm = mm + 1) begin
				// If predication is ignored for this instruction, mark valid and true.
				if (rob[nn].op.pred_mask[1:0]==2'b00) begin
					rob[nn].pred_bit <= 1'b1;
					rob[nn].pred_bitv <= VAL;
				end
				else
				case(pred_tf[rob[nn].op.uop.stream][mm])
				2'b00:	;	// predicate not resolved yet, leave alone.
				2'b11:	; // reserved, not used
				2'b10,2'b01:
					if (rob[nn].op.decbus.pred_no==mm) begin
						// If predication matches result, mark valid and true.
						if (rob[nn].op.pred_mask[1:0] == pred_tf[rob[nn].op.uop.stream][mm]) begin
							rob[nn].op.pred_mask[1:0] <= 2'b00;
							rob[nn].pred_bit <= 1'b1;
							rob[nn].pred_bitv <= VAL;
						end
						// Otherwise, result not matched, instruction should not be executed.
						else begin
							rob[nn].pred_bit <= FALSE;
							rob[nn].pred_bitv <= VAL;
						end
					end
				endcase

				// Predicate resolved?
				if (rob[nn].v && rob[nn].op.decbus.pred) begin
					if (rob[nn].done==2'b11)
						pred_tf[rob[nn].op.uop.stream][rob[nn].op.decbus.pred_no] <= rob[nn].pred_tf;
					else
						pred_tf[rob[nn].op.uop.stream][rob[nn].op.decbus.pred_no] <= 2'b00;
				end
			end
		end
		// Detect hardware fault if predicate is no longer active and there are
		// still outstanding ROB entries waiting for it to resolve.
		foreach (rob[nn]) begin
			for (mm = 0; mm < 32; mm = mm + 1) begin
				if (rob[nn].op.decbus.pred_no==mm && !pred_alloc_map[mm]) begin
					if (!rob[nn].pred_bitv) begin
						rob[nn].pred_bit <= 1'b0;
						rob[nn].pred_bitv <= VAL;
						if (!rob[nn].excv) begin
							rob[nn].exc <= Qupls5_pkg::FLT_PRED;
							rob[nn].excv <= VAL;
						end
					end
				end
			end
		end
	end

	// Detect a "stuck out" situation. This occurs when the out flags are set but
	// there is no longer a functional unit associated with the ROB entry. This
	// causes the machine to hang. Try resetting the "out" status which should
	// cause the instruction to be scheduled again. This situation ha shown up
	// in simulation, but the cause has not been traced. I think it may be due
	// to bit errors. In any case we do not want the machine to hang.
	// This case should not be possible with properly performing hardware.
	if (FALSE)
		foreach (rob[nn]) begin
			if (fnStuckOut(nn))
				rob[nn].out <= 2'b00;
		end

	// Unstick:
	// If the same physical register is valid in a later instruction, then it should
	// be valid for the earlier one. Sometimes the core is not marking a register valid
	// when it should, this causes the core to hang. ToDo: fix this issue and remove
	// the following code.
	/*
	for (nn = 0; nn < ROB_ENTRIES; nn = nn + 1) begin
		if (rob[nn].argA_v && rob[nn].pRa==rob[head[0]].pRa && rob[nn].op.uop.seqnum > rob[head[0]].op.uop.seqnum)
			rob[head[0]].argA_v <= VAL;
		if (rob[nn].argB_v && rob[nn].pRa==rob[head[0]].pRa && rob[nn].op.uop.seqnum > rob[head[0]].op.uop.seqnum)
			rob[head[0]].argB_v <= VAL;
		if (rob[nn].argC_v && rob[nn].pRa==rob[head[0]].pRa && rob[nn].op.uop.seqnum > rob[head[0]].op.uop.seqnum)
			rob[head[0]].argC_v <= VAL;
		if (rob[nn].argD_v && rob[nn].pRa==rob[head[0]].pRa && rob[nn].op.uop.seqnum > rob[head[0]].op.uop.seqnum)
			rob[head[0]].argD_v <= VAL;
		if (rob[nn].argM_v && rob[nn].pRa==rob[head[0]].pRa && rob[nn].op.uop.seqnum > rob[head[0]].op.uop.seqnum)
			rob[head[0]].argM_v <= VAL;
	end
	*/
	// Branchmiss stomping
	// Mark functional units stomped on idle.
	// Invalidate instructions newer than the branch in the ROB.
	// Free up load / store queue entries.
	// Set the stomp flag to update the RAT marking the register valid.
	/*
	if (robentry_stomp[sau0_id] || !rob[sau0_id].v) begin
		sau0_idle <= TRUE;
		sau0_stomp <= TRUE;
	end
	if (robentry_stomp[sau1_id] || !rob[sau1_id].v) begin
		sau1_idle <= TRUE;
		sau1_stomp <= TRUE;
	end
	*/
	if (robentry_stomp[fpu0_id]) begin
		fpu0_idle <= TRUE;
		fpu0_idv <= INV;
		fpu0_stomp <= TRUE;
	end
	if (robentry_stomp[fpu1_id]) begin
		fpu1_idle <= TRUE;
		fpu1_idv <= INV;
		fpu1_stomp <= TRUE;
	end
	if (robentry_stomp[dram0_work.rndx]) begin
		dram0_stomp <= TRUE;
		rob[dram0_work.rndx].done <= 2'b11;
		rob[dram0_work.rndx].out <= 2'b00;
	end
	if (robentry_stomp[dram1_work.rndx]) begin
		dram1_stomp <= TRUE;
		rob[dram1_work.rndx].done <= 2'b11;
		rob[dram1_work.rndx].out <= 2'b00;
	end
	/*
	if (robentry_stomp[agen0_id]) begin// || !rob[agen0_id].v) begin
		agen0_idle <= TRUE;
		agen0_idv <= INV;
		if (dram0_work.rndx==agen0_id)
			dram0_stomp <= TRUE;
	end
	if (Qupls5_pkg::NDATA_PORTS > 1) begin
		if (robentry_stomp[agen1_id]) begin// || !rob[agen1_id].v) begin
			agen1_idle <= TRUE;
			agen1_idv <= INV;
			if (dram1_work.rndx==agen1_id)
				dram1_stomp <= TRUE;
		end
	end
	*/
	// Terminate FCU operation on stomp.

	// Redo instruction as copy target.
	// Invalidate false paths.
	foreach (robentry_cpydst[n3]) begin
		if (robentry_stomp[n3]|robentry_cpydst[n3])	// || bno_bitmap[rob[n3].pc.stream]==1'b0)
			tBranchInvalidate(n3,robentry_cpydst[n3]);
	end

	// This bit to aid the scheduler. There are a lot of bits that must be true
	// before an instruction can issue. These are pre-computed here to reduce the
	// logic levels in the scheduler. It does add a cycle or two of latency, but 
	// is likely done before the instruction comes into consideration by the
	// scheduler. The latency is hidden.
	if (0) begin : gSchedPrecalc

		foreach (rob[n3]) begin
			rob[n3].could_issue <=
					rob[n3].v &&
					rob[n3].cmt==2'b00
				&& !robentry_stomp[n3]
				&& !(&rob[n3].done)
				&& (rob[n3].op.decbus.cpytgt ? (rob[n3].argT_v /*|| rob[g].op.nRt==9'd0*/) : rob[n3].all_args_valid && rob[n3].pred_bit)
				&& (rob[n3].op.decbus.mem ? !rob[n3].fc_dep : TRUE)
				&& (Qupls5_pkg::SERIALIZE ? (rob[(n3+Qupls5_pkg::ROB_ENTRIES-1)%Qupls5_pkg::ROB_ENTRIES].done==2'b11 || rob[(n3+Qupls5_pkg::ROB_ENTRIES-1)%Qupls5_pkg::ROB_ENTRIES].v==INV) : 1'b1)
				//&& !fnPriorFalsePred(g)
				&& !rob[n3].sync_depv
	//			&& |rob[n3].pred_bits
//				&& rob[n3].pred_bitv
				;

			rob[n3].could_issue_nm <= 
					 rob[n3].v
				&& !(&rob[n3].done)
	//												&& !stomp_i[g]
				&& rob[n3].argT_v 
				//&& fnPredFalse(g)
//				&& ~rob[n3].pred_bit
//		    && rob[n3].pred_bitv
				&& Qupls5_pkg::SUPPORT_PRED
				;
		end
	end

	//  Adjust interrupt position to first micro-op of instruction
	// Interrupts are not allowed in the middle of a micro-op stream for
	// instructions.
	
	foreach (rob[n3]) begin
		if (rob[n3].op.uop.lead==1'd0 && rob[n3].op.hwi)
			case(Qupls5_pkg::UOP_STRATEGY)
			1:	tMoveIRQToInstructionStart(n3);
			2:	tDeferToNextInstruction(n3);
			3:	;
			endcase
	end
	
	
	copro_stall1 <= copro_stall;
	if (inject_cl|(~copro_stall & copro_stall1))
		cp_stall <= 1'b0;
end


// ----------------------------------------------------------------------------
// Manage head indexes.
// ----------------------------------------------------------------------------

always_ff @(posedge clk)
if (rst) begin
	foreach(head[n61])
		head[n61] <= 5'(n61);
end
else begin
	// Advance the heads on commit.
	if (do_commit)
		foreach(head[n61])
			head[n61] <= (head[n61] + cmtcnt) % Qupls5_pkg::ROB_ENTRIES;	

	// If the re-order buffer is empty, the the commit pointer should remain
	// where it is until new instructions are queued. Otherwise, if the commit
	// pointer is not pointing at a valid instruction something must have gone
	// wrong with hardware. It may be "fixed" by advancing the head indexes
	// over invalid entries.
	/*
	if (!rob_empty) begin
		if (rob[head[0]].v==INV && rob[head[1]].v==INV && rob[head[2]].v==INV && rob[head[3]].v==INV) begin
			foreach(head[n61])
				head[n61] <= (head[n61] + 4'd4) % Qupls5_pkg::ROB_ENTRIES;	
		end
		else if (rob[head[0]].v==INV && rob[head[1]].v==INV && rob[head[2]].v==INV) begin
			foreach(head[n61])
				head[n61] <= (head[n61] + 4'd3) % Qupls5_pkg::ROB_ENTRIES;	
		end
		else if (rob[head[0]].v==INV && rob[head[1]].v==INV) begin
			foreach(head[n61])
				head[n61] <= (head[n61] + 4'd2) % Qupls5_pkg::ROB_ENTRIES;	
		end
		else if (rob[head[0]].v==INV) begin
			foreach(head[n61])
				head[n61] <= (head[n61] + 4'd1) % Qupls5_pkg::ROB_ENTRIES;	
		end
	end
	*/
end


// ----------------------------------------------------------------------------
// Manage tail indexes.
// ----------------------------------------------------------------------------

always_ff @(posedge clk)
if (rst) begin
	foreach(tails[n62])
		tails[n62] <= 5'(n62);
end
else begin
	// Move tail indexes.		
	if (advance_pipeline_seg2)
		foreach (tails[n62])
			tails[n62] <= (tails[n62] + MWIDTH) % Qupls5_pkg::ROB_ENTRIES;
end


// ----------------------------------------------------------------------------
// External bus arbiter. mux is round-robin.
// ----------------------------------------------------------------------------

wishbone_pkg::wb_cmd_request256_t [5:0] cmds;
wishbone_pkg::wb_cmd_response256_t [5:0] resps;
always_comb cmds[0] = ftatm_req;
always_comb cmds[1] = ftaim_req;
always_comb cmds[2] = ftadm_req[0];
always_comb cmds[3] = cap_tag_req[0];
always_comb cmds[4] = ftadm_req[1];
always_comb cmds[5] = cap_tag_req[1];

always_comb begin ftatm_resp = resps[0]; end
always_comb begin ftaim_resp = resps[1]; end
always_comb begin ftadm_resp[0] = resps[2]; end
always_comb begin cap_tag_resp[0] = resps[3]; end
always_comb begin ftadm_resp[1] = resps[4]; end
always_comb begin cap_tag_resp[1] = resps[5]; end

wb_mux #(.NPORT(6)) utmrmux1
(
	.rst_i(rst),
	.clk_i(clk),
	.req_i(cmds),
	.req_o(wb_req),
	.resp_i(ptable_resp.ack ? ptable_resp : wb_resp),
	.resp_o(resps)
);

// ----------------------------------------------------------------------------
// Performance statistics
// ----------------------------------------------------------------------------

counter #(.WID(64)) utick1
(
	.rst(rst),
	.clk(clk),
	.ce(1'b1),
	.ld(1'b0),
	.d(64'd0),
	.q(tick),
	.tc()
);

counter #(.WID(40)) uicact1
(
	.rst(rst),
	.clk(clk),
	.ce(ihito),
	.ld(1'b0),
	.d(40'd0),
	.q(icache_cnt),
	.tc()
);

counter #(.WID(40)) uiact1
(
	.rst(rst),
	.clk(clk),
	.ce(ihito),
	.ld(1'b0),
	.d(40'd0),
	.q(iact_cnt),
	.tc()
);

count_accum #(.WID($bits(TotInsn))) uratstall1
(
	.rst(rst),
	.clk(clk),
	.ce(rat_stallq),
	.ld(1'b0),
	.d(40'd0),
	.a(40'd1),
	.q(rat_stalls),
	.tc()
);

count_accum #(.WID($bits(TotInsn))) urenstall1
(
	.rst(rst),
	.clk(clk),
	.ce(ren_stallq),
	.ld(1'b0),
	.d(40'd0),
	.a(40'd1),
	.q(ren_stalls),
	.tc()
);

// Total instructions committed.
count_accum #(.WID($bits(TotInsn))) utotins1
(
	.rst(rst),
	.clk(clk),
	.ce(do_commit),
	.ld(1'b0),
	.d(40'd0),
	.a({40'd0,cmtcnt}),
	.q(TotInsn),
	.tc()
);

// Valid instructions committed.
Qupls5_tot_valid_insn #(.WID(40)) utvi1
(
	.rst(rst),
	.clk(clk),
	.ce(do_commit),
	.head(head),
	.rob(rob),
	.cmtcnt(cmtcnt),
	.count(TotValidInsn)
);

Qupls5_count_nops #(.WID(40)) ucnops1
(
	.rst(rst),
	.clk(clk),
	.ce(do_commit),
	.cmtcnt(cmtcnt),
	.head(head),
	.rob(rob),
	.count(marked_insn_count)
);

Qupls5_count_stomped ucs1
(
	.rst(rst),
	.clk(clk),
	.ce(do_commit),
	.cmtcnt(cmtcnt), 
	.head(head),
	.rob(rob),
	.stomp(robentry_stomp),
	.count(stomped_insn)
);

Qupls5_cpytgt_count #(.WID(40)) uctc1
(
	.rst(rst),
	.clk(clk),
	.ce(do_commit),
	.cmtcnt(cmtcnt), 
	.head(head),
	.rob(rob),
	.count(cpytgts)
);


// ============================================================================
// DEBUG
// ============================================================================

// The following only works for simulation. The code needs to be commented
// out for synthesis.
`ifndef SYNTHESIS
// We only want the live value of the register for display.
function value_t fnRegVal;
input pregno_t regno;
begin
	case(urf1.lvt[regno])
	0:	fnRegVal = urf1.gRF.genblk1[0].genblk1[0].urf0.mem[regno];
	1:	fnRegVal = urf1.gRF.genblk1[0].genblk1[1].urf0.mem[regno];
	2:	fnRegVal = urf1.gRF.genblk1[0].genblk1[2].urf0.mem[regno];
	3:	fnRegVal = urf1.gRF.genblk1[0].genblk1[3].urf0.mem[regno];
//	4:	fnRegVal = urf1.gRF.genblk1[0].genblk1[4].urf0.mem[regno];
//	5:	fnRegVal = urf1.gRF.genblk1[0].genblk1[5].urf0.mem[regno];
	endcase
	/*
	case (urf1.lvt[regno])
	2'd0:	fnRegVal = urf1.gRF.genblk1[0].urf0.mem[regno];
	2'd1:	fnRegVal = urf1.gRF.genblk1[0].urf1.mem[regno];
	2'd2:	fnRegVal = urf1.gRF.genblk1[0].urf2.mem[regno];
	2'd3:	fnRegVal = urf1.gRF.genblk1[0].urf3.mem[regno];
	endcase
	*/
end
endfunction

generate begin : gRAT
	if (Qupls5_pkg::SUPPORT_RAT) begin
function fnPregv;
input pregno_t regno;
begin
	fnPregv = uren1.gRAT.genblk1.urat1.currentRegvalid[regno];
end
endfunction
function pregno_t fnPreg;
input aregno_t regno;
begin
	fnPreg = {regno[6:1],uren1.gRAT.genblk1.urat1.currentMap.regmap[regno]};
end
endfunction
end
else begin
function fnPregv;
input pregno_t regno;
begin
	fnPregv = VAL;
end
endfunction
function pregno_t fnPreg;
input aregno_t regno;
begin
	fnPreg = {1'b0,regno};
end
endfunction
end
end
endgenerate

function value_t fnArchRegV;
input aregno_t regno;
begin
	fnArchRegV = gRAT.genblk1.fnPregv(gRAT.genblk1.fnPreg(regno));
end
endfunction

function value_t fnArchRegVal;
input aregno_t regno;
begin
	fnArchRegVal = fnRegVal(gRAT.genblk1.fnPreg(regno));
end
endfunction

task tWriteIP;
input Qupls5_pkg::micro_op_t uop;
begin
	$write("%h.%h.%h", uop.stream.thread,uop.stream.stream,uop.ip);
end
endtask

generate begin : gDisplay
begin
always_ff @(posedge clk) begin: clock_n_debug
	integer i;
	integer j;

	$display("\n\n\n\n\n\n\n\n");
	$display("TIME %0d", $time);
	$display("Instruction sequence");
	$display("--------------------");
	$display("CAC:  %h.%h.%h", pc.stream.thread,pc.stream.stream, pc.cap.offset);
	$write("FETI: %c%h.%h.%h", stomp_fet?"S":"-",icpc.stream.thread,icpc.stream.stream, icpc.cap.offset);
	$display("   cache line: %x", ic_line[1023:0]);
	$write("FETO: %c%h.%h.%h", stomp_fet?"S":"-",pc0_fet.stream.thread,pc0_fet.stream.stream, pc0_fet.cap.offset);
	$display("   cache line: %x", ic_line_fet[1023:0]);
	$write("EXT  %c", stomp_ext?"S":"-"); tWriteIP(pg_ext.pr[0].op.uop);
	$display("  0:%h  1:%h  2:%h  3:%h", pg_ext.pr[0].op.uop, pg_ext.pr[1].op.uop, pg_ext.pr[2].op.uop, pg_ext.pr[3].op.uop);
	$write("TRN  %c", stomp_trn?"S":"-"); tWriteIP(pg_trn.pr[0].op.uop); $display(" ");
	$write("MOQ2 %c",stomp_moq2?"S":"-"); tWriteIP(pg_moq2.pr[0].op.uop);
	$display("  0:%h  1:%h  2:%h  3:%h",	pg_moq2.pr[0].op.uop, pg_moq2.pr[1].op.uop, pg_moq2.pr[2].op.uop, pg_moq2.pr[3].op.uop);
	$write("MOT  %c", stomp_mot?"S":"-"); tWriteIP(pg_mot.pr[0].op.uop);
	$display("  0:%h  1:%h  2:%h  3:%h", pg_mot.pr[0].op.uop, pg_mot.pr[1].op.uop, pg_mot.pr[2].op.uop, pg_mot.pr[3].op.uop);
	$write("DEC  %c", stomp_dec?"S":"-"); tWriteIP(pg_dec.pr[0].op.uop);
	$display("  0:%h  1:%h  2:%h  3:%h", pg_dec.pr[0].op.uop, pg_dec.pr[1].op.uop, pg_dec.pr[2].op.uop, pg_dec.pr[3].op.uop);
	$write("REN  %c", stomp_ren?"S":"-"); tWriteIP(pg_ren.pr[0].op.uop);
	$display("  0:%h  1:%h  2:%h  3:%h", pg_ren.pr[0].op.uop, pg_ren.pr[1].op.uop, pg_ren.pr[2].op.uop, pg_ren.pr[3].op.uop);
	$display("----- Fetch ----- %s", stomp_fet ? stompstr : no_stompstr);
	$display("i$ pc input:  %h.%h.%h", pcs[fet_stream].stream.thread,pcs[fet_stream].stream.stream,fnUcGetAddress(pcs[fet_stream].cap));
	$display("i$ pc output: %h %s #", fnUcGetAddress(pc.cap), ihit ? "ihit" : "    ");
	$display("cache: %x", ic_line[1023:0]);
	$display("----- Instruction Extract ----- %s", stomp_ext ? stompstr : no_stompstr);
	$display("ip 0: %h.%h.%h  1: %h.%h.%h  2: %h.%h.%h  3: %h.%h.%h",
		uiext1.pc_fet[0].stream.thread, uiext1.pc_fet[0].stream.stream, fnUcGetAddress(uiext1.pc_fet[0].cap),
		uiext1.pc_fet[1].stream.thread, uiext1.pc_fet[1].stream.stream, fnUcGetAddress(uiext1.pc_fet[1].cap),
		uiext1.pc_fet[2].stream.thread, uiext1.pc_fet[2].stream.stream, fnUcGetAddress(uiext1.pc_fet[2].cap),
		uiext1.pc_fet[3].stream.thread, uiext1.pc_fet[3].stream.stream, fnUcGetAddress(uiext1.pc_fet[3].cap));
	$display("line: %h", ic_line_fet[1023:0]);
	$display("align: %x", uiext1.ic_line_aligned);
	$display("----- Micro-op Translate ----- %s", stomp_trn ? stompstr : no_stompstr);
	$display("input:");
	$write("ip: "); tWriteIP(pg_ext.pr[0].op.uop); $display(" ");
	$display("line: %h", cline_ext[1023:0]);
	$display("----- Micro-op FIFO ----- %s", stomp_moq2 ? stompstr : no_stompstr);
	$write("ip: "); tWriteIP(pg_moq2.pr[0].op.uop); $display(" ");
	$display("Raw instructions");
	$display("0:%h  1:%h  2:%h  3:%h", pg_moq2.pr[0].op.uop, pg_moq2.pr[1].op.uop, pg_moq2.pr[2].op.uop, pg_moq2.pr[3].op.uop);
	$display("----- Micro-op MOT output ----- %s", stomp_mot ? stompstr : no_stompstr);
	$write("ip: "); tWriteIP(pg_mot.pr[0].op.uop); $display(" ");
	$display("Raw instructions");
	$display("0:%h  1:%h  2:%h  3:%h", pg_mot.pr[0].op.uop, pg_mot.pr[1].op.uop, pg_mot.pr[2].op.uop, pg_mot.pr[3].op.uop);
	/*
	$display("pc0: %h.%h ins0: %h", uiext1.pg_ext.pr[0].pc.pc[23:0], uiext1.pg_ext.pr[0].mcip, uiext1.pg_ext.pr[0].uop[47:0]);
	$display("pc1: %h.%h ins1: %h", uiext1.pg_ext.pr[1].pc.pc[23:0], uiext1.pg_ext.pr[1].mcip, uiext1.pg_ext.pr[1].uop[47:0]);
	$display("pc2: %h.%h ins2: %h", uiext1.pg_ext.pr[2].pc.pc[23:0], uiext1.pg_ext.pr[2].mcip, uiext1.pg_ext.pr[2].uop[47:0]);
	$display("pc3: %h.%h ins3: %h", uiext1.pg_ext.pr[3].pc.pc[23:0], uiext1.pg_ext.pr[3].mcip, uiext1.pg_ext.pr[3].uop[47:0]);
	*/
	if (p_override)
		$display("BSR %h  pc0_fet=%h", new_address_ext, {uiext1.pg_ext.pr[0].op.uop.ip});
	$display("   ");
	/*
	$display("pc0: %h.%h ins0: %h", pg_dec.pr[0].pc.pc[23:0], pg_dec.pr[0].mcip, pg_dec.pr[0].uop[47:0]);
	$display("pc1: %h.%h ins1: %h", pg_dec.pr[1].pc.pc[23:0], pg_dec.pr[1].mcip, pg_dec.pr[1].uop[47:0]);
	$display("pc2: %h.%h ins2: %h", pg_dec.pr[2].pc.pc[23:0], pg_dec.pr[2].mcip, pg_dec.pr[2].uop[47:0]);
	$display("pc3: %h.%h ins3: %h", pg_dec.pr[3].pc.pc[23:0], pg_dec.pr[3].mcip, pg_dec.pr[3].uop[47:0]);
	*/
	if (1) begin	
	$display("----- Physical Registers -----");
	for (i=0; i< 512; i=i+8)
		if (i < 128 || i >= 240 && i < 256)
	    $display("%d: %h%c %d: %h%c %d: %h%c %d: %h%c %d: %h%c %d: %h%c %d: %h%c %d: %h%c #",
	    	i[9:0]+10'd0, fnRegVal(i+0), gRAT.genblk1.fnPregv(i+0) ? "v" : " ",
	    	i[9:0]+10'd1, fnRegVal(i+1), gRAT.genblk1.fnPregv(i+1) ? "v" : " ",
	    	i[9:0]+10'd2, fnRegVal(i+2), gRAT.genblk1.fnPregv(i+2) ? "v" : " ",
	    	i[9:0]+10'd3, fnRegVal(i+3), gRAT.genblk1.fnPregv(i+3) ? "v" : " ",
	    	i[9:0]+10'd4, fnRegVal(i+4), gRAT.genblk1.fnPregv(i+4) ? "v" : " ",
	    	i[9:0]+10'd5, fnRegVal(i+5), gRAT.genblk1.fnPregv(i+5) ? "v" : " ",
	    	i[9:0]+10'd6, fnRegVal(i+6), gRAT.genblk1.fnPregv(i+6) ? "v" : " ",
	    	i[9:0]+10'd7, fnRegVal(i+7), gRAT.genblk1.fnPregv(i+7) ? "v" : " "
	    );
	end

	$display("----- Architectural Registers -----");
	for (i = 0; i < AREGS; i = i + 8)
		/*
		if (i > 48)
			$display("v%d -> %d: %h %d: %h %d: %h %d: %h %d: %h %d: %h %d: %h %d: %h #",
			i[7:0] >> 3'd3,
			8'd0, fnArchRegVal(i+0), 8'd1, fnArchRegVal(i+1), 8'd2, fnArchRegVal(i+2), 8'd3,  fnArchRegVal(i+3), 
			8'd4, fnArchRegVal(i+4), 8'd5, fnArchRegVal(i+5), 8'd6, fnArchRegVal(i+6), 8'd7,  fnArchRegVal(i+7)
			);
		else
		*/
			$display("v%d -> %d/%d: %h%c %d/%d: %h%c %d/%d: %h%c %d/%d: %h%c %d/%d: %h%c %d/%d: %h%c %d/%d: %h%c %d/%d: %h%c #",
			i[7:0] >> 3'd3,
			i[7:0]+8'd0, gRAT.genblk1.fnPreg(i+0), fnArchRegVal(i+0), fnArchRegV(i+0)?"v":" ",
			i[7:0]+8'd1, gRAT.genblk1.fnPreg(i+1), fnArchRegVal(i+1), fnArchRegV(i+1)?"v":" ",
			i[7:0]+8'd2, gRAT.genblk1.fnPreg(i+2), fnArchRegVal(i+2), fnArchRegV(i+2)?"v":" ",
			i[7:0]+8'd3, gRAT.genblk1.fnPreg(i+3), fnArchRegVal(i+3), fnArchRegV(i+3)?"v":" ",
			i[7:0]+8'd4, gRAT.genblk1.fnPreg(i+4), fnArchRegVal(i+4), fnArchRegV(i+4)?"v":" ",
			i[7:0]+8'd5, gRAT.genblk1.fnPreg(i+5), fnArchRegVal(i+5), fnArchRegV(i+5)?"v":" ",
			i[7:0]+8'd6, gRAT.genblk1.fnPreg(i+6), fnArchRegVal(i+6), fnArchRegV(i+6)?"v":" ",
			i[7:0]+8'd7, gRAT.genblk1.fnPreg(i+7), fnArchRegVal(i+7), fnArchRegV(i+7)?"v":" "
			);

	$display("----- Rename ----- %s", stomp_ren ? stompstr : no_stompstr);
	$write("ip:"); tWriteIP(pg_ren.pr[0].op.uop); $display(" ");
	$display("REN: 0:%h  1:%h  2:%h  3:%h", pg_ren.pr[0].op.uop, pg_ren.pr[1].op.uop, pg_ren.pr[2].op.uop, pg_ren.pr[3].op.uop);
	for (i = 0; i < MWIDTH; i = i + 1)
		$write("pRs1[%d]=%b ", i, pg_ren.pr[i].op.pRs1);
	$display(" ");
	$display("next_current_map=%h ", uren1.gRAT.genblk1.urat1.uscm1.next_current_map.regmap);
	$display("current_map=%h ", uren1.gRAT.genblk1.urat1.uscm1.current_map.regmap);
	/*
	for (i = 0; i < 4; i = i + 1) begin
		$display("%d: Rd=%d/%d Rs1=%d/%d Rs2=%d/%d Rs3=%d/%d  Rs=%d/%d", i,
			uren1.aRd_dec[i], uren1.pRd_dec[i],
			uren1.pg_ren.pr[i].op.decbus.Rs1, uren1.gRAT.genblk1.urat1.prn[i*6+0],
			uren1.pg_ren.pr[i].op.decbus.Rs2, uren1.gRAT.genblk1.urat1.prn[i*6+1],
			uren1.pg_ren.pr[i].op.decbus.Rs3, uren1.gRAT.genblk1.urat1.prn[i*6+2],
			uren1.pg_ren.pr[i].op.decbus.Rd, uren1.gRAT.genblk1.urat1.prn[i*6+5]
		);
	end
	*/
	/*
	$display("pc0: %x.%x ins0: %x  Rt: %d->%d%c  Rs: %d->%d%c  Ra: %d->%d%c  Rb: %d->%d%c  Rc: %d->%d%c",
		pg_ren.pr[0].pc.pc[23:0], pg_ren.pr[0].mcip, pg_ren.pr[0].uop[63:0],
		pg_ren.pr[0].nRt, Rt0_ren, Rt0_renv?"v":" ",
		pg_ren.pr[0].aRt, prn[3], prnv[3]?"v":" ",
		pg_ren.pr[0].aRa, prn[0], prnv[0]?"v": " ",
		pg_ren.pr[0].aRb, prn[1], prnv[1]?"v":" ",
		pg_ren.pr[0].aRc, prn[2], prnv[2]?"v":" ");
	$display("pc1: %x.%x ins1: %x  Rt: %d->%d%c  Rs: %d->%d%c  Ra: %d->%d%c  Rb: %d->%d%c  Rc: %d->%d%c", pg_ren.pr[1].pc.pc[23:0], pg_ren.pr[1].mcip, pg_ren.pr[1].uop[63:0], 
		pg_ren.pr[1].nRt, Rt1_ren, Rt1_renv?"v":" ",
		pg_ren.pr[1].aRt, prn[7], prnv[7]?"v":" ",
		pg_ren.pr[1].aRa, prn[4], prnv[4]?"v":" ",
		pg_ren.pr[1].aRb, prn[5], prnv[5]?"v":" ",
		pg_ren.pr[1].aRc, prn[6], prnv[6]?"v":" ");
	$display("pc2: %x.%x ins2: %x  Rt: %d->%d%c  Rs: %d->%d%c  Ra: %d->%d%c  Rb: %d->%d%c  Rc: %d->%d%c", pg_ren.pr[2].pc.pc[23:0], pg_ren.pr[2].mcip, pg_ren.pr[2].uop[63:0],
		pg_ren.pr[2].nRt, Rt2_ren, Rt2_renv?"v":" ",
		pg_ren.pr[2].aRt, prn[11], prnv[11]?"v":" ",
		pg_ren.pr[2].aRa, prn[8], prnv[8]?"v":" ",
		pg_ren.pr[2].aRb, prn[9], prnv[9]?"v":" ",
		pg_ren.pr[2].aRc, prn[10], prnv[10]?"v":" ");
	$display("pc3: %x.%x ins3: %x  Rt: %d->%d%c  Rs: %d->%d%c  Ra: %d->%d%c  Rb: %d->%d%c  Rc: %d->%d%c", pg_ren.pr[3].pc.pc[23:0], pg_ren.pr[3].mcip, pg_ren.pr[3].uop[63:0],
		pg_ren.pr[3].nRt, Rt3_ren, Rt3_renv?"v":" ",
		pg_ren.pr[3].aRt, prn[15], prnv[15]?"v":" ",
		pg_ren.pr[3].aRa, prn[12], prnv[12]?"v":" ",
		pg_ren.pr[3].aRb, prn[13], prnv[13]?"v":" ",
		pg_ren.pr[3].aRc, prn[14], prnv[14]?"v":" ");
	*/
//	$display("----- Queue Time ----- %s", (stomp_que && !stomp_quem) ? stompstr : no_stompstr);
	$display("----- Queue ----- ");
	for (i = 0; i < Qupls5_pkg::ROB_ENTRIES; i = i + 1) begin
    $write("%c%c%c sn:%h %d: %c%c%c%c%c%c %c lsq:%c %c %c%d Rd%d/%d %h ",
			(i[4:0]==head[0])?67:46,
			(i[4:0]==tails[0])?81:46,
			rob[i].rstp ? "r" : " ",
			rob[i].op.uop.seqnum,
			i[5:0],
			rob[i].v?"v":"-",
			rob[i].done[0]?"d":"-",
			rob[i].done[1]?"d":"-",
			rob[i].out[0]?"o":"-",
			rob[i].out[1]?"o":"-",
			rob[i].bt?"t":"-",
			rob_memissue[i]?"i":"-",
			rob[i].lsq?"q":"-",
			rob[i].stomped ? "S" : robentry_stomp[i]?"s":"-",
			(rob[i].op.decbus.cpytgt ? "c" : rob[i].op.decbus.fc ? "b" : rob[i].op.decbus.mem ? "m" : "a"),
			rob[i].op.uop.opcode, 
			rob[i].op.decbus.Rd, rob[i].op.nRd, rob[i].exc);
		$display("Rs%d/%d %h%c Rs1%d/%d=%h %c Rs2%d/%d=%h %c Rs3%d/%d=%h %c I=%h %h.%h.%h cp:%h ins=%h #",
			rob[i].op.decbus.Rd, rob[i].op.pRd, fnRegVal(rob[i].op.pRd), rob[i].argT_v?"v":" ",
			rob[i].op.decbus.Rs1, rob[i].op.pRs1, fnRegVal(rob[i].op.pRs1), rob[i].argA_v?"v":" ",
			rob[i].op.decbus.Rs2, rob[i].op.pRs2, fnRegVal(rob[i].op.pRs2), rob[i].argB_v?"v":" ",
			rob[i].op.decbus.Rs3, rob[i].op.pRs3, fnRegVal(rob[i].op.pRs3), rob[i].argC_v?"v":" ",
			rob[i].op.decbus.immb,//argI,
			rob[i].op.uop.stream.thread, rob[i].op.uop.stream.stream, rob[i].op.uop.ip,
			rob[i].op.uop.checkpoint,
			rob[i].op.uop[63:0]
		);
	end
	$display("----- Dispatch -----");
	foreach (rse[i]) begin
		if (SUPPORT_XPIPE[i])
			$display("%d%c%c rob[%d]: IP:%h.%h.%h Ins=%h Rd%d/%d Rs1%d/%d Rs2%d/%d Rs3%d/%d Imm=%h", 
				i[2:0],rse[i].v?"v":" ",xpipe_rse[i].v?"v":" ",rse[i].rndx,
				rse[i].pc.stream.thread,rse[i].pc.stream.stream,rse[i].pc.cap.offset[31:0],
				rse[i].uop.opcode,
				rse[i].arg[3].aRn, rse[i].nRd,
				rse[i].arg[0].aRn, rse[i].arg[0].pRn,
				rse[i].arg[1].aRn, rse[i].arg[1].pRn,
				rse[i].arg[2].aRn, rse[i].arg[2].pRn,
				rse[i].argI
			);
	end
	$display("----- Reservation Stations -----");
	for (i = 0; i < 6; i = i + 1) begin
		if (SUPPORT_XPIPE[i]) begin
			case(i)
			1:
				begin
					for (j = 0; j < NRSE_XPIPE1; j = j + 1)
					$display("%db%b%c: rndx: %d  arg[0]: r%d %h %c  arg[1]: r%d %h %c  argI: %h ", i,
						rs_busy[1],gXpipe1Station.genblk1.uxpipe1st.rse[j].busy?"b":" ",gXpipe1Station.genblk1.uxpipe1st.rse[j].rndx,
						gXpipe1Station.genblk1.uxpipe1st.rse[j].arg[0].pRn,gXpipe1Station.genblk1.uxpipe1st.rse[0].arg[0].val,
						gXpipe1Station.genblk1.uxpipe1st.rse[j].arg[0].v?"v":"-",
						gXpipe1Station.genblk1.uxpipe1st.rse[j].arg[1].pRn,gXpipe1Station.genblk1.uxpipe1st.rse[0].arg[1].val,
						gXpipe1Station.genblk1.uxpipe1st.rse[j].arg[1].v?"v":"-",
						gXpipe1Station.genblk1.uxpipe1st.rse[j].argI
				);
				$display("----------------------------");
				end
			2:
				begin
					for (j = 0; j < NRSE_XPIPE2; j = j + 1)
					$display("%db%b%c: rndx: %d  arg[0]: r%d %h %c  arg[1]: r%d %h %c  argI: %h ", i,
						rs_busy[2],gXpipe2Station.genblk1.uxpipe2st.rse[j].busy?"b":" ",gXpipe2Station.genblk1.uxpipe2st.rse[j].rndx,
						gXpipe2Station.genblk1.uxpipe2st.rse[j].arg[0].pRn,gXpipe2Station.genblk1.uxpipe2st.rse[0].arg[0].val,
						gXpipe2Station.genblk1.uxpipe2st.rse[j].arg[0].v?"v":"-",
						gXpipe2Station.genblk1.uxpipe2st.rse[j].arg[1].pRn,gXpipe2Station.genblk1.uxpipe2st.rse[0].arg[1].val,
						gXpipe2Station.genblk1.uxpipe2st.rse[j].arg[1].v?"v":"-",
						gXpipe2Station.genblk1.uxpipe2st.rse[j].argI
				);
				end
			4:
				begin
					for (j = 0; j < NRSE_XPIPE4; j = j + 1)
					$display("%db%b%c: rndx: %d  arg[0]: r%d %h %c  arg[1]: r%d %h %c  argI: %h ", i,
						rs_busy[4],gXpipe4RS.genblk1.uxpipe4st.rse[j].busy?"b":" ",gXpipe4RS.genblk1.uxpipe4st.rse[j].rndx,
						gXpipe4RS.genblk1.uxpipe4st.rse[j].arg[0].pRn,gXpipe4RS.genblk1.uxpipe4st.rse[0].arg[0].val,
						gXpipe4RS.genblk1.uxpipe4st.rse[j].arg[0].v?"v":"-",
						gXpipe4RS.genblk1.uxpipe4st.rse[j].arg[1].pRn,gXpipe4RS.genblk1.uxpipe4st.rse[0].arg[1].val,
						gXpipe4RS.genblk1.uxpipe4st.rse[j].arg[1].v?"v":"-",
						gXpipe4RS.genblk1.uxpipe4st.rse[j].argI
				);
				end
			/*
			5:
				begin
					$display("%d: arg[0]: %h %c  arg[1]: %h %c  argI: %h", i,
						gXpipe5RS.genblk1.uxpipe5st.rse[0].arg[0].val,
						gXpipe5RS.genblk1.uxpipe5st.rse[0].arg[0].v?"v":"-",
						gXpipe5RS.genblk1.uxpipe5st.rse[0].arg[1].val,
						gXpipe5RS.genblk1.uxpipe5st.rse[0].arg[1].v?"v":"-",
						gXpipe5RS.genblk1.uxpipe5st.rse[0].argI
				);
				end
			*/
			default:	;
			endcase
		end
	end
	$display("----- LSQ -----");
	for (i = 0; i < Qupls5_pkg::LSQ_ENTRIES; i = i + 1) begin
		$display("%c%c sn:%h %d: %d %c%c%c v%h p%h data:%h %c #", (i[2:0]==lsq_head.row)?72:46,(i[2:0]==lsq_tail.row)?84:46,
			lsq[i][0].sn, i[2:0],
			lsq[i][0].rndx,lsq[i][0].store ? "S": lsq[i][0].load ? "L" : "-",
			lsq[i][0].v?"v":" ",lsq[i][0].agen?"a":" ",lsq[i][0].vadr,lsq[i][0].padr,
			lsq[i][0].res[511:0],lsq[i][0].datav?"v":" "
		);
	end
	$display("----- AGEN -----");
	$display(" I=%h A=%h B=%h %c%h pc:%h #",
		agen0_rse.argI, agen0_rse.arg[0].val, agen0_rse.arg[1].val,
		 ((fnIsLoad(agen0_rse.uop) || fnIsStore(agen0_rse.uop)) ? 109 : 97),
		agen0_op, agen0_pc);
	$display("idle:%d res:%h rid:%d #", agen0_idle, agen0_adr, agen0_rse.rndx);
	if (Qupls5_pkg::NAGEN > 1) begin
		$display(" I=%h A=%h B=%h %c%h pc:%h #",
			agen1_rse.argI, agen1_rse.arg[0].val, agen1_rse.arg[1].val,
			 ((fnIsLoad(agen1_rse.uop) || fnIsStore(agen1_rse.uop)) ? 109 : 97),
			agen1_op, agen1_pc);
		$display("idle:%d res:%h rid:%d #", agen1_idle, agen1_adr, agen1_rse.rndx);
	end
	$display("----- Memory -----");
	$display("%d%c v%h p%h, %h %c%d %o #",
	    dram0, dram0_ack?"A":" ", dram0_work.vaddr, dram0_work.paddr, dram0_work.data, ((dram0_work.load || dram0_work.cload || dram0_work.cload_tags || dram0_work.store || dram0_work.cstore) ? 109 : 97), dram0_work.op, dram0_work.rndx);
	if (Qupls5_pkg::NDATA_PORTS > 1) begin
	$display("%d v%h p%h %h %c%d %o #",
	    dram1, dram1_work.vaddr, dram1_work.paddr, dram1_work.data, ((dram1_work.load || dram1_work.cload || dram1_work.cload_tags || dram1_work.store || dram1_work.cstore) ? 109 : 97), dram1_work.op, dram1_work.rndx);
	end
//	$display("%d %h %h %c%d %o #",
//	    dram2, dram2_addr, dram2_data, (fnIsFlowCtrl(dram2_op) ? 98 : (dram2_load || dram2_store) ? 109 : 97), 
//	    dram2_op, dram2_id);
	$display("%d %h %o %h #", dram0_oper.oper.v, dram0_work.data, dram0_work.rndx, dram0_oper.exc);
	$display("%d %h %o %h #", dram1_oper.oper.v, dram1_work.data, dram1_work.rndx, dram1_oper.exc);

	$display("----- FCU -----");
	$display("eval:%c A=%h B=%h I=%h", takb?"T":"F", fcu_rse.arg[0].val, fcu_rse.arg[1].val, fcu_rse.argI);
	$display("bt:%c pc=%h id=%d ", fcu_bt ? "T":"F", fcu_rse.pc.cap.offset, fcu_rse.rndx);
	$display("miss: %c misspc=%h.%h instr=%h disp=%h", fcu_branchmiss?"T":"F",fcu_misspc1.stream,fcu_misspc1.cap.offset, fcu_rse.uop[63:0],
		{{37{fcu_instr.uop[63]}},fcu_instr.uop[63:44],3'd0}
	);

	$display("----- XPIPE -----");
	for (i = 0; i < 6; i = i + 1) begin
		if (SUPPORT_XPIPE[i]) begin
			$display("I=%h T=%h A=%h B=%h C=%h %c%d pc:%h #",
				xpipe_rseo[i].argI, xpipe_rseo[i].arg[4].val, xpipe_rseo[i].arg[0].val, xpipe_rseo[i].arg[1].val, xpipe_rseo[i].arg[2].val,
				 ((fnIsLoad(xpipe_rseo[i].uop) || fnIsStore(xpipe_rseo[i].uop)) ? 109 : 97),
				xpipe_rseo[i].uop.opcode, xpipe_rseo[i].pc.cap.offset);
			$display("res:%h rid:%d #", xpipe_res[i], xpipe_rseo[i].rndx);
		end
	end

	$display("----- Writeback -----");
	$display("frq rd=%b empty=%b", fuq_rd, fuq_empty);
	foreach(wrport0_v[i]) begin
//		if (SUPPORT_XPIPE[i])
			$display("%d: %c we%h R%d=%h %h",
				i[3:0], wrport0_v[i] ? "v" : " ", wrport0_we[i], wrport0_Rt[i], wrport0_res[i], wrport0_tag[i]
			);
	end

	$display("----- Commit -----");
	$display("0: %h #", commit0_id);
	$display("1: %h #", commit1_id);
	$display("2: %h #", commit2_id);
	$display("3: %h #", commit3_id);

	$display("----- Stats -----");	
`ifndef SYNTHESIS
	IPC = real'(TotInsn)/real'(tick);
	PIPC = (PIPC > IPC) ? PIPC : IPC;
`else
	IPC = 4;
	PIPC = 4;
`endif
	$display("Clock ticks: %d Instructions: %d:%d IPC: %f Peak: %f", tick, TotInsn, TotValidInsn, IPC, PIPC);
	$display("Copy targets: %d", cpytgts);
	$display("Stomped instructions: %d", stomped_insn);
	$display("Stalls for checkpoints: %d", rat_stalls-ren_stalls);
	$display("Stalls due to renamer: %d", ren_stalls);
	$display("Stalls due to I-Cache miss: %d", tick - icache_cnt);
end
end
end
endgenerate
`endif

// ============================================================================
// Support functions and tasks
// ============================================================================

function fnFPSync;
input ndx;
integer n;
begin
	fnFPSync = FALSE;
	foreach (rob[n])
		if (rob[n].v && rob[n].op.decbus.fence && rob[n].op.decbus.immb[7:0]==8'h22)
			fnFPSync = TRUE;
end
endfunction

// Search for a prior flow control op. This forces flow control op to be performed
// in program order.

function fnPriorFC;
input rob_ndx_t ndx;
integer n;
begin
	fnPriorFC = FALSE;
	foreach (rob[n])
		if (rob[n].op.uop.stream==rob[ndx].op.uop.stream && rob[n].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[n].op.decbus.fc && !(&rob[n].done))
			fnPriorFC = TRUE;
end
endfunction

function fnPriorMem;
input rob_ndx_t ndx;
integer n;
begin
	fnPriorMem = FALSE;
	foreach (rob[n])
		if (rob[n].op.uop.stream==rob[ndx].op.uop.stream && rob[n].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[n].op.decbus.mem && !(&rob[n].done))
			fnPriorMem = TRUE;
end
endfunction

function fnPriorSync;
input rob_ndx_t ndx;
integer n;
begin
	fnPriorSync = FALSE;
	foreach (rob[n])
		if (rob[n].op.uop.stream==rob[ndx].op.uop.stream && rob[n].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[n].op.decbus.sync)
			fnPriorSync = TRUE;
end
endfunction

// Select the FPCSR
// This comes directly from the register if not found in the ROB.

function Qupls5_pkg::fp_status_reg_t fnFPCSR;
input rob_ndx_t ndx;
integer n;
integer closest;
begin
	fnFPCSR = fpcsr;		// read from FPCSR register by default
	closest = 65535;		// really far away
`ifdef SUPPORT_STATIC_RM	
	foreach (rob[n])
		// if valid and comes before ndx and closer than previous closest
		if (rob[n].v && rob[n].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[n].op.uop.seqnum < rob[closest].op.uop.seqnum && rob[n].argFPCSR_vv) begin
			closest = n;
			fnFPCSR = rob[n].argFPCSR;
		end
`endif
end
endfunction

function fnFPCSRv;
input rob_ndx_t ndx;
integer n;
integer closest;
begin
	fnFPCSRv = TRUE;		// automatically valid by default
	closest = 65535;		// really far away
`ifdef SUPPORT_STATIC_RM	
	foreach (rob[n])
		// if valid and comes before ndx and closer than previous closest
		if (rob[n].v && rob[n].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[n].op.uop.seqnum < rob[closest].op.uop.seqnum && rob[n].argFPCSR_v) begin
			closest = n;
			fnFPCSRv = rob[n].argFPCSR_vv;
		end
`endif
end
endfunction

/*
task tZeroSyncDep;
input [5:0] syncno;
integer n3;
begin
	for (n3 = 0; n3 < ROB_ENTRIES; n3 = n3 + 1)
		if (rob[n3].sync_no==syncno)
			rob[n3].sync_no <= 6'd0;
end
endtask

task tZeroFcDep;
input [5:0] fcno;
integer n3;
begin
	for (n3 = 0; n3 < ROB_ENTRIES; n3 = n3 + 1)
		if (rob[n3].fc_no==fcno)
			rob[n3].fc_no <= 6'd0;
end
endtask
*/

task tInvalidateDependents;
input rob_ndx_t ndx;
input rob_ndx_t dndx;
begin
	if (rob[dndx].op.uop.seqnum > rob[ndx].op.uop.seqnum) begin
		if (rob[dndx].op.pRd==rob[ndx].op.nRd && 
			rob[dndx].op.pRd!=9'd0) begin
			rob[dndx].argT_v <= INV;
		end
	end
end
endtask

// Test if a predicate's IP is one instruction prior to an instruction. Only
// the least significant eight bits of the IP is checked since there are only
// a small number of instructions in the queue.

function fnPredPCMatch;
input [7:0] pc1;
input [7:0] pc2;
begin
	fnPredPCMatch = pc1==(pc2 - 8'd06);
end
endfunction

// Detect if an instruction has a predicate. Done by checking the IP values.
// A predicate will always have a IP value that is one instructions
// prior to the predicated one.

function fnHasPred;
input rob_ndx_t ndx;
integer n32;
begin
	fnHasPred = FALSE;
	fnHasPred = rob[ndx].predino > 4'd0;
	/*
	for (n32 = 0; n32 < ROB_ENTRIES; n32 = n32 + 1) begin
		if (rob[n32].v && rob[n32].op.decbus.pred 
		&& fnPredPCMatch(rob[n32].pc[7:0],rob[ndx].pc[7:0])
		&& !rob[ndx].op.decbus.vec
		&& rob[ndx].v)
			return (TRUE);
	end
	*/
end
endfunction

// Detect "stuck out" situation. Stuck out occurs if an instruction is marked
// out, but no-longer has a functional unit associated with it. Not sure why
// this happens but it hangs the machine when it does. So, the situation is
// detected and the machine set back to a prior to out state.

function fnStuckOut;
input rob_ndx_t n;
begin
	fnStuckOut = FALSE;
	if (|rob[n].out && rob[n].done==2'b00 && rob[n].v && 
		!((n==sau0_id && !sau0_idle)
			|| (n==sau1_id && !sau1_idle)
			|| (n==fpu0_id && !fpu0_idle)
			|| (n==fpu1_id && !fpu1_idle)
			|| n==agen0_id
			|| n==agen1_id
			|| (n==fcu_rse.rndx && fcu_rse.v)
			))
	fnStuckOut = TRUE;
	if ((&rob[n].out) && (&rob[n].done) && rob[n].v)
		fnStuckOut = TRUE;
end
endfunction

// Set predicate status bits according to mask. Predicate status bits are set
// in groups of eight, since there may be a maximum of eight lanes in a 
// register if the lanes are byte sized.

function [7:0] fnPredStatus;
input [2:0] mask;
input [7:0] argA;
input [7:0] argB;
input [7:0] argC;
input [7:0] argD;
integer n30;
begin
	for (n30 = 0; n30 < 8; n30 = n30 + 1)
		case(mask)
		3'd0:	fnPredStatus[n30] = 1'b1;
		3'd1:	fnPredStatus[n30] = argA[n30];
		3'd2:	fnPredStatus[n30] = argB[n30];
		3'd3:	fnPredStatus[n30] = argC[n30];
		3'd3:	fnPredStatus[n30] = argD[n30];
		default:	fnPredStatus[n30] = 8'h00;
		endcase
end
endfunction

function fnValidate;
input pregno_t rg;
integer n;
begin
	fnValidate = FALSE;
	foreach (rob[n])
		if (rob[n].op.nRd==rg && rob[n].done==2'b11)
			fnValidate = TRUE;
end
endfunction

// Find the next non-NOP. Used to skip over constant zones.

function rob_ndx_t fnFindNextNonNop;
input rob_ndx_t st;
integer p1,p2,p3,p4,p5,p6;
begin
	p1 = (st + 1) % Qupls5_pkg::ROB_ENTRIES;
	p2 = (st + 2) % Qupls5_pkg::ROB_ENTRIES;
	p3 = (st + 3) % Qupls5_pkg::ROB_ENTRIES;
	p4 = (st + 4) % Qupls5_pkg::ROB_ENTRIES;
	p5 = (st + 5) % Qupls5_pkg::ROB_ENTRIES;
	p6 = (st + 6) % Qupls5_pkg::ROB_ENTRIES;
	if (!rob[p1].op.decbus.nop)
		fnFindNextNonNop = p1;
	else if (!rob[p2].op.decbus.nop)
		fnFindNextNonNop = p2;
	else if (!rob[p3].op.decbus.nop)
		fnFindNextNonNop = p3;
	else if (!rob[p4].op.decbus.nop)
		fnFindNextNonNop = p4;
	else if (!rob[p5].op.decbus.nop)
		fnFindNextNonNop = p5;
	else
		fnFindNextNonNop = p6;
end
endfunction


// Detect if there is a target register assignment acting as a source of data
// for the specified register. Used at commit time to verify that it is possible
// to supply data to all outstanding source operands.

function fnFindSource;
input rob_ndx_t ndx;
input aregno_t rg;
integer n;
begin
	fnFindSource = FALSE;
	foreach (rob[n]) begin
		if (rob[n].op.decbus.Rd==rg && rob[n].op.uop.seqnum < rob[ndx].op.uop.seqnum)
			fnFindSource = TRUE;
	end
end
endfunction

// Detect if a ROB entry already has an LSQ entry. Used at queue time to prevent
// the same ROB entry from using multiple LSQ entries.

function fnIsInLSQ;
input rob_ndx_t id;
integer n18r, n18c;
begin
	fnIsInLSQ = FALSE;
	for (n18r = 0; n18r < Qupls5_pkg::LSQ_ENTRIES; n18r = n18r + 1) begin
		for (n18c = 0; n18c < 2; n18c = n18c + 1) begin
			if (lsq[n18r][n18c].rndx==id && lsq[n18r][n18c].v==VAL) begin
				fnIsInLSQ = TRUE;
			end
		end
	end
end
endfunction

// Register name bypassing logic. The target register for the previous clock
// cycle will not have been updated in the RAT in time for it to be used in
// source register renames for the instructions queuing in the clock. So, the
// regnames are bypassed.
/*
task tBypassRegnames;
input rob_ndx_t ndx;
input Qupls5_pkg::pipeline_reg_t db;
input Qupls5_pkg::pipeline_reg_t pdb;
input Av;
input Bv;
input Cv;
input Tv;
input Mv;
begin
	if (pdb.v) begin
		if (db.decbus.Ra == pdb.decbus.Rt && !db.decbus.Raz) begin
			rob[ndx].op.pRa <= pdb.nRt;
			if (fnSourceAv(db) | db.decbus.has_imma | Av)
				rob[ndx].argA_v <= VAL;
			tAllArgsValid(ndx, fnSourceAv(db) | db.decbus.has_imma | Av, 1'b0, 1'b0, 1'b0, 1'b0);
		end
		if (db.decbus.Rb == pdb.decbus.Rt && !db.decbus.Rbz) begin
			rob[ndx].op.pRb <= pdb.nRt;
			if (fnSourceBv(db) | (db.decbus.has_Rb ? 1'b0 : db.decbus.has_immb) | Bv)
				rob[ndx].argB_v <= VAL;
			tAllArgsValid(ndx, 1'b0, fnSourceBv(db) | db.decbus.has_immb | Bv, 1'b0, 1'b0, 1'b0);
		end
		if (db.decbus.Rc == pdb.decbus.Rt && !db.decbus.Rcz) begin
			rob[ndx].op.pRc <= pdb.nRt;
			if (fnSourceCv(db) | db.decbus.has_immc | Cv)
				rob[ndx].argC_v <= VAL;
			tAllArgsValid(ndx, 1'b0, 1'b0, fnSourceCv(db) | db.decbus.has_immc | Cv, 1'b0, 1'b0);
		end
		if (db.decbus.Rt == pdb.decbus.Rt && !db.decbus.Rtz) begin
			rob[ndx].op.pRt <= pdb.nRt;
			if (fnSourceTv(db) | Tv)
				rob[ndx].argD_v <= VAL;
			tAllArgsValid(ndx, 1'b0, 1'b0, 1'b0, fnSourceTv(db) | Tv, 1'b0);
		end
		if (db.decbus.Rm == pdb.decbus.Rt) begin
			rob[ndx].op.pRm <= pdb.nRt;
			if (fnSourceMv(db) | Mv)
				rob[ndx].argM_v <= VAL;
			tAllArgsValid(ndx, 1'b0, 1'b0, 1'b0, 1'b0, fnSourceMv(db) | Mv);
		end
	end
end
endtask
*/

// It takes a clock cycle for the register file to update. An update matching
// the physical regno will not be valid until a cycle later. So, a pending
// valid flag is set. This flag is set to allow the real valid flag to be
// updated in the next cycle.
/*
task tValidateArg;
input rob_ndx_t nn;
input pregno_t Rt;
input v;
input value_t val;
begin
	if (rob[nn].argA_v == INV && rob[nn].op.pRa == Rt && rob[nn].v == VAL && v == VAL)
    rob[nn].argA_vp <= VAL;
	if (rob[nn].argB_v == INV && rob[nn].op.pRb == Rt && rob[nn].v == VAL && v == VAL)
    rob[nn].argB_vp <= VAL;
	if (rob[nn].argC_v == INV && rob[nn].op.pRc == Rt && rob[nn].v == VAL && v == VAL)
    rob[nn].argC_vp <= VAL;
	if (rob[nn].argD_v == INV && rob[nn].op.pRt == Rt && rob[nn].v == VAL && v == VAL)
    rob[nn].argD_vp <= VAL;
	if (rob[nn].argM_v == INV && rob[nn].op.pRm == Rt && rob[nn].v == VAL && v == VAL)
    rob[nn].argM_vp <= VAL;
`ifdef IS_SIM
	if (rob[nn].argA_v == INV && rob[nn].op.pRa == Rt && rob[nn].v == VAL && v == VAL)
    rob[nn].argA <= val;
	if (rob[nn].argB_v == INV && rob[nn].op.pRb == Rt && rob[nn].v == VAL && v == VAL)
    rob[nn].argB <= val;
	if (rob[nn].argD_v == INV && rob[nn].op.pRt == Rt && rob[nn].v == VAL && v == VAL)
    rob[nn].argD <= val;
	if (rob[nn].argM_v == INV && rob[nn].op.pRm == Rt && rob[nn].v == VAL && v == VAL)
    rob[nn].argM <= val;
`endif    
	if (rob[nn].argC_v == INV && rob[nn].op.pRc == Rt && rob[nn].v == VAL && v == VAL)
    rob[nn].argC <= val;
end
endtask	    
*/

// Called to invalidate ROB entries after a branch miss.

task tBranchInvalidate;
input rob_ndx_t ndx;
input cpytgt;
integer nn;
begin
//	rob[ndx].v <= cpytgt ? rob[ndx].v : 5'd0;
	rob[ndx].excv <= INV;
	if (cpytgt)
		rob[ndx].op.decbus.cpytgt <= TRUE;
	if (cpytgt) begin
		rob[ndx].op.decbus.sau <= TRUE;
		rob[ndx].op.decbus.fpu <= FALSE;
		rob[ndx].op.decbus.fc <= FALSE;
		rob[ndx].op.decbus.mem <= FALSE;
		rob[ndx].op.uop.opcode <= Qupls5_pkg::OP_NOP;
		rob[ndx].done <= {FALSE,FALSE};
		rob[ndx].out <= {FALSE,FALSE};
	end
	else begin
		rob[ndx].done <= {TRUE,TRUE};
		rob[ndx].out <= {FALSE,FALSE};
	end
//		rob[ndx].cndx <= miss_cp;
	if (ndx==agen0_rse.rndx) begin
		if (dram0_work.rndx==agen0_rse.rndx)
			dram0_stomp <= TRUE;
	end
	if (Qupls5_pkg::NDATA_PORTS > 1) begin
		if (ndx==agen1_rse.rndx) begin
			if (dram1_work.rndx==agen1_rse.rndx)
				dram1_stomp <= TRUE;
		end
	end
	for (nn = 0; nn < Qupls5_pkg::ROB_ENTRIES; nn = nn + 1) begin
		if (robentry_stomp[nn] && rob[nn].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[nn].op.nRd==rob[ndx].op.pRd) begin
			if (rob[ndx].op.pRd!=9'd0)
				rob[ndx].argT_v <= INV;
		end
	end
end
endtask


// Used at commit time when the queue entry is no longer needed.

task tInvalidateQE;
input rob_ndx_t ndx;
begin
	rob[ndx].stomped <= FALSE;
	if (rob[ndx].v)
		rob[ndx].cmt <= 2'b01;
	rob[ndx].done <= {INV,INV};
	rob[ndx].out <= {INV,INV};
//	rob[ndx].lsq <= INV;
end
endtask

// Check if a QFEXT modifier made it to commit without having a following FPU
// operation. This should generally not happen, but if it does it would stall
// the machine. So, we just treat the QFEXT like a NOP and release the ALU so
// the machine can be on its way. Note that the QFEXT would block execution of
// other ALU ops, so it may act a bit like a SYNC instruction. Another option
// may be to exception.

task tCheckQFExtDone;
input rob_ndx_t head;
begin
	if (rob[head].v && rob[head].op.decbus.qfext && !rob[(head+1)%Qupls5_pkg::ROB_ENTRIES].op.decbus.fpu && sau0_id==head) begin
		if (rob[head].done!=2'b11) begin
			sau0_idle1 <= TRUE;
			sau0_idv <= INV;
			sau0_done <= TRUE;
	    rob[sau0_id].done <= 2'b11;
			rob[sau0_id].out <= {INV,INV};
		end
	end
end
endtask


// Invalidate LSQ entries associated with a ROB entry.
// Note that only valid entries are invalidated as invalid entries may be
// about to be used by enqueue logic.

task tInvalidateLSQ;
input integer n;
input rob_ndx_t id;
input can;
input cmt;
input value_t data;
integer n18r, n18c;
begin
	n18r = rob[id].lsqndx.row;
	n18c = rob[id].lsqndx.col;
//	rob[id].lsq <= FALSE;
//	if (lsq[n18r][n18c].v==VAL) begin
		lsq_cmd[n].cmd <= Qupls5_pkg::LSQ_CMD_INV;
		lsq_cmd[n].lndx <= rob[id].lsqndx;
		lsq_cmd[n].rndx <= id;
		lsq_cmd[n].n <= 0;
		lsq_cmd[n].cmt <= cmt;
		lsq_cmd[n].can <= can;
		lsq_cmd[n].data <= data;
		lsq_cmd[n].flags <= 0;
		lsq_cmd[n].datav <= INV;
//				lsq_cmd_ndx = lsq_cmd_ndx + 2'd1;
		// It is possible that a load operation already in progress got
		// cancelled.
		// tInvalidateLSQ is called only after the instruction is done.
		// Cannot stomp on something already done.
		/*
		if (dram0_work.rndx==id)
			dram0_stomp <= TRUE;
		if (Qupls5_pkg::NDATA_PORTS > 1 && dram1_work.rndx==id)
			dram1_stomp <= TRUE;
		*/
		if (can)
			cpu_request_cancel[id] <= 1'b1;
//	end
end
endtask


// Increment LSQ virtual address to next page and trigger agen again.

task tIncLSQAddr;
input integer n;
input rob_ndx_t id;
begin
	lsq_cmd[n].cmd <= Qupls5_pkg::LSQ_CMD_INCADR;
	lsq_cmd[n].lndx <= rob[id].lsqndx;
	lsq_cmd[n].rndx <= id;
	lsq_cmd[n].n <= 0;
	lsq_cmd[n].cmt <= FALSE;
	lsq_cmd[n].can <= FALSE;
	lsq_cmd[n].data <= 0;
	lsq_cmd[n].flags <= 0;
	lsq_cmd[n].datav <= INV;
//				lsq[n18r][n18c].shift <= lsq[n18r][n18c].shift2;
end
endtask


// Update the address fields in the LSQ entries.
// Invoked once the address has been translated.

task tSetLSQ;
input integer n;
input rob_ndx_t id;
input address_t padr;
begin
	lsq_cmd[n].cmd <= Qupls5_pkg::LSQ_CMD_SETADR;
	lsq_cmd[n].lndx <= rob[id].lsqndx;
	lsq_cmd[n].rndx <= id;
	lsq_cmd[n].n <= 0;
	lsq_cmd[n].cmt <= FALSE;
	lsq_cmd[n].can <= FALSE;
	lsq_cmd[n].data <= padr;
	lsq_cmd[n].flags <= 0;
	lsq_cmd[n].datav <= INV;
end
endtask


// Reset.
// A lot of resets to keep simulation happy.

task tReset;
begin
	vl <= 5'd8;
	for (n14 = 0; n14 < 5; n14 = n14 + 1) begin
		kernel_vectors[n14].cap.base <= 64'd0;
		kernel_vectors[n14].cap.top <= 65'h10000000000000000;
		kernel_vectors[n14].cap.offset <= 64'hffffffffFFFFFC00;
		kernel_vectors[n14].cap.perms <= 24'hffffff;
		kernel_vectors[n14].cap.otype <= 24'hffffff;
		kernel_vectors[n14].cap.flags <= 4'h1;	// Use DDC
		kernel_vectors[n14].stream <= 7'd1;
		syscall_vectors[n14].cap.base <= 64'h0;
		syscall_vectors[n14].cap.top <= 65'h10000000000000000;
		syscall_vectors[n14].cap.offset <= 64'hffffffffFFFFFC00;
		syscall_vectors[n14].cap.perms = 24'hffffff;
		syscall_vectors[n14].cap.otype = 24'hffffff;
		syscall_vectors[n14].cap.flags = 4'h1;
		syscall_vectors[n14].stream <= 7'd1;
	end
	next_pending_ipl <= 6'd63;
	err_mask <= 64'd0;
	excir <= {26'd0,Qupls5_pkg::OP_NOP};
	excmiss <= FALSE;
	excmisspc.stream <= 5'd1;
	excmisspc.cap.offset <= 32'hFFFFFFC0;
	excret <= FALSE;
	exc_ret_pc <= 32'hFFFFFFC0;
	exc_ret_pc.stream <= 5'd1;
	exc_ret_carry_mod <= 32'd0;
	cr0 <= 64'd0;
	cr0.pl <= 8'hFF;					// highest priority
	cr0.om <= Qupls5_pkg::OM_SECURE;
	cr0.dbg <= TRUE;
	cr0.ipl <= 6'd63;				// non-maskable interrupts only
	/* This must be setup by software
	sr_stack[0] <= 64'd0;
	sr_stack[0].pl <= 8'hFF;
	sr_stack[0].om <= OM_SECURE;
	sr_stack[0].dbg <= FALSE;
	sr_stack[0].ipl <= 6'd63;
	pc_stack[0] <= 
	*/
	asid_reg <= 64'd0;
	ip_asid <= 16'd0;
//	postfix_mask <= 'd0;
	dram0_stomp <= 32'd0;
	dram0_ldip <= FALSE;
	dram1_stomp <= 32'd0;
	panic <= `PANIC_NONE;
	foreach (rob[n14]) begin
		rob[n14] <= {$bits(Qupls5_pkg::rob_entry_t){1'd0}};
		rob[n14].op.uop.seqnum <= 8'd0;
		rob[n14].exc <= Qupls5_pkg::FLT_NONE;
		rob[n14].op.decbus.cause <= Qupls5_pkg::FLT_NONE;
		rob[n14].op.exc <= Qupls5_pkg::FLT_NONE;
		rob[n14].op.hwi <= 1'b0;
	end
	/*
	for (n14 = 0; n14 < BEB_ENTRIES; n14 = n14 + 1) begin
		beb[n14] <= {$bits(beb_entry_t){1'd0}};
	end
	*/
	xpipe0_available <= 1;
	sau0_dataready <= 0;
	xpipe1_available <= 1;
	sau1_dataready <= 0;
	sau0_out <= INV;
	sau1_out <= INV;
	fpu0_out <= INV;
	fpu0_idle <= TRUE;
	fpu0_available <= 1;
	fpu0_idv <= INV;
	fpu0_done1 <= FALSE;
	fpu1_idle <= TRUE;
	fpu1_idv <= INV;
	fpu1_done1 <= FALSE;
	fcu_available <= 1;
//	fcu_exc <= FLT_NONE;
	fcu_state1 <= INV;
//	fcu_branch_resolved <= INV;
	fcu_v3 <= INV;
	fcu_v4 <= INV;
	fcu_v5 <= INV;
	fcu_v6 <= INV;
//	fcu_idle <= TRUE;
//	fcu_idv <= INV;
	fcu_bl <= FALSE;
	fcu_new <= FALSE;
	brtgtv <= INV;
	brtgtvr <= INV;
//	fcu_argC <= 'd0;
	/*
	for (n11 = 0; n11 < Qupls5_pkg::NDATA_PORTS; n11 = n11 + 1) begin
		dramN[n11] <= 'd0;
		dramN_load[n11] <= 'd0;
		dramN_loadz[n11] <= 'd0;
		dramN_store[n11] <= 'd0;
		dramN_addr[n11] <= 'd0;
		dramN_data[n11] <= 'd0;
		dramN_sel[n11] <= 'd0;
		dramN_ack[n11] <= 'd0;
		dramN_memsz[n11] <= Thor2024pkg::nul;
		dramN_tid[n11] = {4'd0,n11[0],3'd0};
	end
	*/
	grplen[0] <= 6'd0;
	grplen[1] <= 6'd0;
	grplen[2] <= 6'd0;
	grplen[3] <= 6'd0;
//	group_len <= 6'd0;
	last[0] <= 1'b1;
	last[1] <= 1'b1;
	last[2] <= 1'b1;
	last[3] <= 1'b1;
	lsq_head <= 3'd0;
	sau0_idle1 <= TRUE;
	sau1_idle1 <= TRUE;
	sau0_done <= TRUE;
	sau1_done <= TRUE;
	sau0_idv <= INV;
	sau1_idv <= INV;
	brtgtv <= FALSE;
	pc_in_sync <= TRUE;
	ls_bmf <= 1'd0;
	reg_bitmask <= 64'd0;
	commit0_id <= Qupls5_pkg::ROB_ENTRIES-4;
	commit1_id <= Qupls5_pkg::ROB_ENTRIES-3;
	commit2_id <= Qupls5_pkg::ROB_ENTRIES-2;
	commit3_id <= Qupls5_pkg::ROB_ENTRIES-1;
	commit_br0 <= FALSE;
	commit_call0 <= FALSE;
	commit_ret0 <= FALSE;
	commit_jmp0 <= FALSE;
	commit_br1 <= FALSE;
	commit_call1 <= FALSE;
	commit_ret1 <= FALSE;
	commit_jmp1 <= FALSE;
	commit_br2 <= FALSE;
	commit_call2 <= FALSE;
	commit_ret2 <= FALSE;
	commit_jmp2 <= FALSE;
	commit_br3 <= FALSE;
	commit_call3 <= FALSE;
	commit_ret3 <= FALSE;
	commit_jmp3 <= FALSE;
	for (n14 = 0; n14 < $size(cmtav); n14 = n14 + 1) begin
		cmtav[n14] <= INV;
		cmtaiv[n14] <= INV;
		cmtaa[n14] <= 8'd0;
		cmtap[n14] <= 10'd0;
		cmta_cp[n14] <= 5'd0;
	end
	pack_regs <= FALSE;
	scale_regs <= 3'd4;
	sau0_stomp <= FALSE;
	sau1_stomp <= FALSE;
	fpu0_stomp <= FALSE;
	fpu1_stomp <= FALSE;
	dram0_stomp <= FALSE;
	dram1_stomp <= FALSE;
	stompstr <= "(stomped)";
	no_stompstr <= "         ";
	vgm <= 64'hFFFFFFFFFFFFFFFF;
	for (n14 = 0; n14 < 4; n14 = n14 + 1) begin
		vrm[n14] <= 64'hFFFFFFFFFFFFFFFF;
		vex[n14] <= 64'h0;
	end
	vn <= 2'd0;
	mc_orid <= 5'd0;
	predino = 4'd0;
	predrndx = 5'd0;
	cpu_request_cancel <= {Qupls5_pkg::ROB_ENTRIES{1'b0}};
	groupno <= {$bits(seqnum_t){1'b0}};
	sync_no <= 6'd0;
	fc_no <= 6'd0;
	/*
	advance_msi <= FALSE;
	advance_irq_fifo <= FALSE;
	*/
	irq_wr_en <= FALSE;
	
	irq_downcount <= 8'd00;
	irq_downcount_base <= 8'd10;
	irq_resolved <= FALSE;
	alloc_irq_stream <= FALSE;
	
	ssm_flag <= FALSE;
	pred_alloc_map <= 32'h0;
	flush_pipeline <= 1'b0;
	cp_stall <= 1'b0;
	loadflags_buf <= 256'd0;
	storeflags_buf <= 256'd0;
	thread_probability[0] <= 8'hFF;
	thread_probability[1] <= 8'h00;
	thread_probability[2] <= 8'h00;
	thread_probability[3] <= 8'h00;
	thread_probability[4] <= 8'h00;
	thread_probability[5] <= 8'h00;
	thread_probability[6] <= 8'h00;
	thread_probability[7] <= 8'h00;
	foreach (pred_done[n14])
		pred_done[n14] <= TRUE;
	foreach (pred_ins_done[n14])
		pred_ins_done[n14] <= 8'hFF;
	foreach (pred_buf[n14])
		pred_buf[n14] <= value_zero;
	stream_resolved <= 32'hFFFFFFFF;
	vcfg_num <= 64'd0;
	vcfg_cat <= 64'd0;
	pending_done <= {$bits(rob_bitmask_t){1'b0}};
end
endtask

task tEnqueGroupHdr;
input seqnum_t sn;
input [7:0] tail;
input Qupls5_pkg::pipeline_group_reg_t pg;
begin
	pgh[tail].v <= VAL;
	pgh[tail].cndxv <= INV;
	pgh[tail].chkpt_freed <= FALSE;
	pgh[tail].sn <= sn;
	/*
	pgh[tail>>2].has_branch <= |(
		db0.brclass|
		db1.brclass|
		db2.brclass|
		db3.brclass
		);
	*/
end
endtask

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// Queue instruction.
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

task tEnque;
input integer which;
input seqnum_t sn;
input seqnum_t grp;
input Qupls5_pkg::rob_entry_t robe;
input pt;
input rob_ndx_t tail;
input flush;
input stomp;
input ornop;
input checkpt_ndx_t cndxq;
input checkpt_ndx_t pndxq;
input rob_ndx_t grplen;
input last;
input pregno_t [NRENAME-1:0] prn_ren;

integer n12;
integer n13;
integer i;
Qupls5_pkg::decode_bus_t db;
reg [5:0] next_sync_no;
reg [5:0] next_fc_no;
reg [2:0] dtail;
Qupls5_pkg::pc_address_ex_t next_brtgt;
reg next_brtgtv;
begin
	dtail = {1'b0,tail[1:0]};
	db = robe.op.decbus;

	/*
	if (FALSE) begin
		next_sync_no = sync_no + 2'd1;
		if (next_sync_no==6'd0)
			next_sync_no = 6'd1;
		if (db.sync)
			sync_no <= next_sync_no;

		next_fc_no = fc_no + 2'd1;
		if (next_fc_no==6'd0)
			next_fc_no = 6'd1;
		if (db.fc)
			fc_no <= next_fc_no;

		rob[tail].sync_no <= db.sync ? next_sync_no : 6'd0;
		rob[tail].sync_dep <= sync_no;
		rob[tail].fc_no <= db.fc ? next_fc_no : 6'd0;
		rob[tail].fc_dep <= fc_no;
	end
	*/
	// Drop the in-order pipeline register onto the queue.
	rob[tail].op <= robe.op;
	rob[tail].this_ndx <= tail;
	rob[tail].pghn <= tail/MWIDTH;
	rob[tail].pghn_irq <= tail/MWIDTH;
	rob[tail].flush <= flush;
	rob[tail].sync_dep <= sync_ndx;
	rob[tail].sync_depv <= sync_ndxv;
	rob[tail].fc_dep <= TRUE;

	// "dynamic" fields, these fields may change after enqueue
	rob[tail].op.uop.seqnum <= sn;
	rob[tail].pred_tf <= 2'b00;	// unknown
//	rob[tail].pred_shadow_size <= db.pred_shadow_size;
	// NOPs are valid regardless of predicate status
	rob[tail].pred_bitv <= db.nop;
	rob[tail].pred_bit <= db.nop;
//	if (db.pred)
//		pred_tf[db.pred_no] <<= 2'b00;
	
//	rob[tail].orid <= mc_orid;
//	rob[tail].br_cndx <= cndxq;

//		else
//			rob[tail].done <= {VAL,INV};
	rob[tail].out <= {INV,INV};
	rob[tail].lsq <= INV;
	rob[tail].takb <= 1'b0;
	rob[tail].op.bt <= pt;

	// Check for decode exception, but not if it is being stomped on.
	// If it is stomped on, we do not care.
	if (!(ornop|stomp)) begin
		rob[tail].exc <= db.cause;
		rob[tail].excv <= db.cause != Qupls5_pkg::FLT_NONE;
	end
	else begin
		rob[tail].exc <= Qupls5_pkg::FLT_NONE;
		rob[tail].excv <= FALSE;
	end
	if (db.has_imma)
		rob[tail].op.uop.src[0] <= 1'b0;
	rob[tail].argA_v <= Qupls5_pkg::fnSourceRs1v(robe.op.uop) | db.has_imma;
	rob[tail].argB_v <= Qupls5_pkg::fnSourceRs2v(robe.op.uop) | (db.has_Rs2 ? 1'b0 : db.has_immb);
	rob[tail].argC_v <= Qupls5_pkg::fnSourceRs3v(robe.op.uop) | db.has_immc;
	rob[tail].argD_v <= Qupls5_pkg::fnSourceRs4v(robe.op.uop);
	rob[tail].argDRM_v <= Qupls5_pkg::fnSourceArgSv(robe.op.uop);
	rob[tail].argT_v <= Qupls5_pkg::fnSourceRdv(robe.op.uop);
	rob[tail].argFPCSR_v <= Qupls5_pkg::fnSourceArgSv(robe.op.uop);
	rob[tail].argFPCSR_vv <= FALSE;
	/*
	if (db.Rs2z)
		rob[tail].argB_v <= VAL;
	if (db.Rs3z)
		rob[tail].argC_v <= VAL;
	*/
	// In some cases all the register values are essentially valid already, so
	// indicate that the register read is done. This lets dispatch dispatch the
	// instruction sooner.
	rob[tail].reg_read_done <=
		(Qupls5_pkg::fnSourceRs1v(robe.op) | db.has_imma | db.Rs1z) && 
		(Qupls5_pkg::fnSourceRs2v(robe.op) | (db.has_Rs2 ? 1'b0 : db.has_immb)) && 
		(Qupls5_pkg::fnSourceRs3v(robe.op) | db.has_immc) &&
		Qupls5_pkg::fnSourceRs4v(robe.op) && 
		Qupls5_pkg::fnSourceArgSv(robe.op) &&
		Qupls5_pkg::fnSourceRdv(robe.op)
		;
	rob[tail].all_args_valid <=
		(Qupls5_pkg::fnSourceRs1v(robe.op) | db.has_imma | db.Rs1z) && 
		(Qupls5_pkg::fnSourceRs2v(robe.op) | (db.has_Rs2 ? 1'b0 : db.has_immb)) && 
		(Qupls5_pkg::fnSourceRs3v(robe.op) | db.has_immc) &&
		Qupls5_pkg::fnSourceRs4v(robe.op) && 
		Qupls5_pkg::fnSourceArgSv(robe.op) &&
		Qupls5_pkg::fnSourceRdv(robe.op)
		;
	/*
		(fnSourceRs1v(ins) | db.has_imma) &&
		(fnSourceRs2v(ins) | (db.has_Rb ? 1'b0 : db.has_immb)) &&
		(fnSourceRs3v(ins) | db.has_immc) &&
		(fnSourceRdv(ins)) &&
		(fnSourceCiv(ins))
		;
	*/
	rob[tail].could_issue <= FALSE;
	rob[tail].could_issue_nm <= FALSE;
	// "static" fields, these fields remain constant after enqueue
	rob[tail].grp <= grp;
	rob[tail].brtgt <= Qupls5_pkg::fnTargetIP(robe.op.uop.ip,db.immc);
	// Set the interrupt return address to this instruction.
	rob[tail].eip_offs <= robe.eip_offs;
	rob[tail].om <= cr0.om;
	rob[tail].rm <= db.rm==3'd7 ? fpcsr.rm : db.rm;
`ifndef SYNTHESIS
	rob[tail].argI <= db.immb;
`endif	
//	rob[tail].rmd <= fpscr.rmd;
//	rob[tail].op <= ins;
//	rob[tail].cndx <= cndxq;//db.br ? pndxq : cndxq;
//	rob[tail].op.nRt <= nRt;//db.Rtz ? 10'd0 : nRt;
//	rob[tail].group_len <= grplen;
	rob[tail].last <= last;
	rob[tail].v <= robe.v;
	if (robe.v)
		rob[tail].cmt <= 2'b00;
	else
		rob[tail].cmt <= 2'b01;
//	rob[tail].v <= 5'd1;
	if (!stomp && db.v && !brtgtv) begin
		if (db.br & pt) begin
			next_brtgt <= Qupls5_pkg::fnTargetIP(robe.op.uop.ip,db.immc);
			next_brtgtv <= VAL;	// ToDo: Fix
		end
	end
	// Vector instructions are treated as NOPs as they expand into scalar ops.
	// Should not see any vector instructions at queue time.
	// If the instruction enqueues it must have been through the renamer.
	// Propagate the target register to the new target by turning the instruction
	// into a copy-target.
	if (db.nop) begin
		rob[tail].op.decbus.sau <= FALSE;
		rob[tail].op.decbus.fpu <= FALSE;
		rob[tail].op.decbus.fc <= FALSE;
		rob[tail].op.decbus.load <= FALSE;
		rob[tail].op.decbus.vload <= FALSE;
		rob[tail].op.decbus.vload_ndx <= FALSE;
		rob[tail].op.decbus.store <= FALSE;
		rob[tail].op.decbus.vstore <= FALSE;
		rob[tail].op.decbus.vstore_ndx <= FALSE;
		rob[tail].op.decbus.mem <= FALSE;
		// Instructions with NOP semantics are already done, they do not need to be
		// processed further.
		rob[tail].done <= {VAL,VAL};
	end

	if (ornop|(Qupls5_pkg::SUPPORT_BACKOUT ? 1'b0 : stomp)) begin
		rob[tail].op.decbus.cpytgt <= TRUE;
		rob[tail].op.decbus.sau <= TRUE;
		rob[tail].op.decbus.fpu <= FALSE;
		rob[tail].op.decbus.fc <= FALSE;
		rob[tail].op.decbus.load <= FALSE;
		rob[tail].op.decbus.vload <= FALSE;
		rob[tail].op.decbus.vload_ndx <= FALSE;
		rob[tail].op.decbus.store <= FALSE;
		rob[tail].op.decbus.vstore <= FALSE;
		rob[tail].op.decbus.vstore_ndx <= FALSE;
		rob[tail].op.decbus.mem <= FALSE;
//		rob[tail].op.ins <= {57'd0,OP_NOP};
//		rob[tail].argA_v <= VAL;
		rob[tail].argB_v <= VAL;
		rob[tail].argC_v <= VAL;
		rob[tail].argD_v <= VAL;
		rob[tail].argT_v <= VAL;
//		next_robe.argD_v <= VAL;
//		next_robe.argM_v <= VAL;
//		next_robe.done <= {TRUE,TRUE};
	end

	// In the shadow of a BSR a target register may be assigned by the renamer.
	// There is not an easy way to undo this assignment, so we keep it and modify
	// the instruction to be a NOP operation.
//	else if (stomp)
//		next_robe.op.decbus.cpytgt <= TRUE;
	begin
		rob[tail].op.pRs1 <= prn_ren[6*which+0];
		rob[tail].op.pRs2 <= prn_ren[6*which+1];
		rob[tail].op.pRs3 <= prn_ren[6*which+2];
		rob[tail].op.pRs4 <= prn_ren[6*which+3];
		rob[tail].op.pRd <= prn_ren[6*which+4];
		rob[tail].op.pDRM <= prn_ren[6*which+5];
	end	
	rob[tail].op.decbus.erc <= db.store;
//	rob[tail].op <= next_robe.op;
	brtgt <= next_brtgt;
	brtgtv <= next_brtgtv;
	// under construction
	// What gets put into the ROB gets put into the dispatch buffer.
//	dbf[dtail] <= next_robe;
	ddc <= {$bits(uc64_capability_t){1'b0}};
	ddc.base <= 64'd0;
	ddc.top <= 65'h10000000000000000;
	ddc.perms <= 24'hffffff;
	ddc.otype <= 24'hffffff;
	pending_done[tail] <= FALSE;
end
endtask


task tAllArgsValid;
input rob_ndx_t ndx;
input Av;
input Bv;
input Cv;
input Dv;
input Tv;
begin
	
	if (Av) rob[ndx].argA_v <= VAL;
	if (Bv) rob[ndx].argB_v <= VAL;
	if (Cv) rob[ndx].argC_v <= VAL;
	if (Dv) rob[ndx].argD_v <= VAL;
	if (Tv) rob[ndx].argT_v <= VAL;
	rob[ndx].all_args_valid <=
		(rob[ndx].argA_v | Av) &&
		(rob[ndx].argB_v | Bv) &&
		(rob[ndx].argC_v | Cv) &&
		(rob[ndx].argD_v | Dv) &&
		(rob[ndx].argT_v | Tv) &&
		(rob[ndx].pred_bit)
	;
	
end
endtask

// Queue to the load / store queue.

task tEnqueLSE;
input Qupls5_pkg::lsq_ndx_t ndx;
input rob_ndx_t id;
input [3:0] n;
input cpu_types_pkg::virtual_address_t vadr;
input cpu_types_pkg::value_t mask;
input datav;
integer n1;
begin
	lsq_cmd[n].cmd <= Qupls5_pkg::LSQ_CMD_ENQ;
	lsq_cmd[n].lndx <= ndx;
	lsq_cmd[n].rndx <= id;
	lsq_cmd[n].n <= n;
	lsq_cmd[n].data <= vadr;
	lsq_cmd[n].datav <= datav;
	lsq_cmd[n].mask <= mask;
	lsq_cmd[n].can <= FALSE;
	lsq_cmd[n].cmt <= FALSE;
	lsq_cmd[n].flags <= 8'h00;
end
endtask

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// Commit miscellaneous instructions to machine state.
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

task tOddballCommit;
input v;
input rob_ndx_t head;
begin
	/*
	if (rob[head].op.decbus.boi) begin
		if (rob[head].bt) begin
			if (rob[head].v) begin
				// Ensure interrupts are still enabled.
				if (cr0.mie || pgh[head[5:2]].irq.level==6'd63)
					tProcessExc(head,rob[head].op.pc,rob[head].op.uop.num,TRUE,FALSE);
				// The IRQ processing should not have been taken, it is a branch miss.
				else begin
					excir <= rob[head].op;
					excid <= head;
					excmissgrp <= head>>2;
					excmisspc.pc <= rob[head].op.pc;
					excmiss <= TRUE;
					irq_wr_en <= TRUE;
					irq2_din <= pgh[head[5:2]].irq;
				end
			// If instruction got invalidated, write the IRQ to the FIFO so it may
			// be picked up again.
			else begin
				excir <= rob[head].op;
				excid <= head;
				excmissgrp <= head>>2;
				excmisspc.pc <= rob[head].op.pc;
				excmiss <= TRUE;
				irq_wr_en <= TRUE;
				irq2_din <= pgh[head[5:2]].irq;
			end
		end
		// else: Here there was no interrupt, nothing to do.
	end
	*/
	if (v) begin
		// FPCSR update?
		if (rob[head].argFPCSR_v && rob[head].argFPCSR_vv)
			fpcsr <= rob[head].argFPCSR;
		if (!rob[head].op.decbus.cpytgt) begin
			if (rob[head].op.decbus.csr) begin
				if (rob[head].op.decbus.Rs2==7'd0)
					case(rob[head].op.uop.op3[1:0])
					2'd0:	;	// readCSR
//					2'd1:	tWriteCSR(rob[head].arg[63:0],{2'b0,rob[head].op.uop.imm2[13:0]});
//					2'd2:	tSetbitCSR(rob[head].arg[63:0],{2'b0,rob[head].op.uop.imm2[13:0]});
//					2'd3:	tClrbitCSR(rob[head].arg[63:0],{2'b0,rob[head].op.uop.imm2[13:0]});
					endcase
				else if (SUPPORT_CAPABILITIES && rob[head].op.decbus.Rs2==5'd1)
					case(rob[head].op.uop.op3[1:0])
					2'd0:	;	// readCSR
//					2'd1:	tWriteCapCSR(rob[head].arg,{2'b0,rob[head].op.uop.imm2[13:0]});
					2'd2:	;
					2'd3:	;
					endcase
			end
			else if (rob[head].op.decbus.irq)
				tProcessHwi(head,rob[head].op.uop.num,{rob[head].op.uop.Rs2[0],rob[head].op.uop.Rs1}==6'd63 ? 4'b0001 : 4'b0010);
			else if (rob[head].op.decbus.brk)
				tProcessExc(head,rob[head].op.uop.ip+32'd4,rob[head].op.uop.num);
			else if (rob[head].op.decbus.sys)
				tProcessExc(head,rob[head].op.uop.ip+32'd4,rob[head].op.uop.num);
			else if (rob[head].op.decbus.eret)
				tProcessEret(rob[head].op[22:19]==5'd2,rob[head].op[23]==1'b1);
			else if (rob[head].op.decbus.rex)
				tRex(head,rob[head].op);
		end
		// If interrupts are still enabled at commit, go do interrupt processing.
		if (rob[head].op.hwi && pgh[rob[head].pghn_irq].hwi && pgh[rob[head].pghn_irq].irq.level == 6'd63)	// NMI
			tProcessHwi(head,rob[head].op.uop.num,4'b0001);
		else if (rob[head].op.hwi && pgh[rob[head].pghn_irq].hwi && pgh[rob[head].pghn_irq].irq.level > cr0.ipl && cr0.mie)
			tProcessHwi(head,rob[head].op.uop.num,4'b0010);
		else if (pgh[rob[head].pghn_irq].hwi)
			tProcessHwi(head,rob[head].op.uop.num,4'b0100);
	end
	else if (pgh[rob[head].pghn_irq].hwi)
		tProcessHwi(head,rob[head].op.uop.num,4'b1000);
	
end
endtask

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// CSR Read / Update tasks
//
// Important to use the correct assignment type for the following, otherwise
// The read won't happen until the clock cycle.
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

task tReadCSR;
output value_t res;
input [15:0] regno;
begin
	if (Qupls5_pkg::operating_mode_t'(regno[13:12]) <= cr0.om) begin
		$display("regno: %h, om=%d", regno, cr0.om);
		casez(regno[15:0])
		Qupls5_pkg::CSR_VCFG_NUM:	res = vcfg_num;
		Qupls5_pkg::CSR_VCFG_CAT:	res = vcfg_cat;
		Qupls5_pkg::CSR_MCORENO:	res = coreno_i;
		Qupls5_pkg::CSR_SR:		res = cr0;
		Qupls5_pkg::CSR_TICK:	res = tick;
		Qupls5_pkg::CSR_ASID:	res = asid_reg;
		Qupls5_pkg::CSR_THREAD_WEIGHT:	
			res = {thread_probability[7],thread_probability[6],thread_probability[5],thread_probability[4],
						thread_probability[3],thread_probability[2],thread_probability[1],thread_probability[0]};
		16'h3080:	res = sr_stack[0];
		(Qupls5_pkg::CSR_MEPC+0):	res = pc_stack[0].cap.offset;
		16'b0011000000110???:	res = kernel_vectors[regno[2:0]].cap.offset;
		16'b0010000000110???:	res = kernel_vectors[regno[2:0]].cap.offset;
		16'b0001000000110???:	res = kernel_vectors[regno[2:0]].cap.offset;
		16'b0011000000111???:	res = syscall_vectors[regno[2:0]].cap.offset;
		16'b0010000000111???:	res = syscall_vectors[regno[2:0]].cap.offset;
		16'b0001000000111???:	res = syscall_vectors[regno[2:0]].cap.offset;
		/*
		CSR_SCRATCH:	res = scratch[regno[13:12]];
		CSR_MHARTID: res = hartid_i;
		CSR_MCR0:	res = cr0|(dce << 5'd30);
		CSR_PTBR:	res = ptbr;
		CSR_HMASK:	res = hmask;
		CSR_KEYS:	res = keys2[regno[0]];
		CSR_SEMA: res = sema;
//		CSR_FSTAT:	res = fpscr;
		CSR_MBADADDR:	res = badaddr[regno[13:12]];
		CSR_CAUSE:	res = cause[regno[13:12]];
		CSR_MTVEC:	res = tvec[regno[1:0]];
		CSR_UCA:
			if (regno[3:0]==4'd7)
				res = xip.offs;
			else if (regno[3:0] < 4'd8)
				res = xca.offs;
			else
				res = 64'd0;
		CSR_MCA,CSR_HCA,CSR_SCA:
			if (regno[3:0]==4'd7)
				res = xip.offs;
			else
				res = xca.offs;
		CSR_MPLSTACK:	res = plStack;
		CSR_MPMSTACK:	res = pmStack;
		CSR_MVSTEP:	res = estep;
		CSR_MVTMP:	res = vtmp;
		CSR_TIME:	res = wc_time;
		CSR_MSTATUS:	res = status[3];
		CSR_MTCB:	res = tcbptr;
//		CSR_DSTUFF0:	res = stuff0;
//		CSR_DSTUFF1:	res = stuff1;
		*/
		Qupls5_pkg::CSR_TOTINSN:	res = TotInsn;
		Qupls5_pkg::CSR_TOTVALIDINSN:	res = TotValidInsn;
		Qupls5_pkg::CSR_CPYDST: res = cpytgts;
		default:	res = 64'd0;
		endcase
	end
	else
		res = 64'd0;
end
endtask

task tReadCapCSR;
output uc64_capability_t res;
output cpu_types_pkg::flags_t res_flags;
input [15:0] regno;
begin
	res_flags = 8'h00;
	if (Qupls5_pkg::operating_mode_t'(regno[13:12]) <= cr0.om) begin
		$display("regno: %h, om=%d", regno, cr0.om);
		casez(regno[15:0])
		(Qupls5_pkg::CSR_MEPC+0):	begin res = pc_stack[0].cap; res_flags = 8'hC0; end
		16'b0011000000110???:	begin res = kernel_vectors[regno[2:0]].cap; res_flags = 8'hC0; end
		16'b0010000000110???:	begin res = kernel_vectors[regno[2:0]].cap; res_flags = 8'hC0; end
		16'b0001000000110???:	begin res = kernel_vectors[regno[2:0]].cap; res_flags = 8'hC0; end
		16'b0011000000111???:	begin res = syscall_vectors[regno[2:0]].cap; res_flags = 8'hC0; end
		16'b0010000000111???:	begin res = syscall_vectors[regno[2:0]].cap; res_flags = 8'hC0; end
		16'b0001000000111???:	begin res = syscall_vectors[regno[2:0]].cap; res_flags = 8'hC0; end
		Qupls5_pkg::CSR_DDC:	begin res = ddc; res_flags = 8'hC0; end
		default:	begin res = 256'd0; res_flags = 8'h00; end
		endcase
	end
	else
		res = 256'd0;
end
endtask

task tWriteCSR;
input value_t val;
input [15:0] regno;
begin
	if (Qupls5_pkg::operating_mode_t'(regno[13:12]) <= cr0.om) begin
		casez(regno[15:0])
		Qupls5_pkg::CSR_SR:		
			begin
				cr0 <= val;
				set_pending_ipl <= TRUE;
				next_pending_ipl <= val[10:5];
				irq_downcount_base <= 4'd8;
			end
		Qupls5_pkg::CSR_ASID: 	asid_reg <= val;
		Qupls5_pkg::CSR_THREAD_WEIGHT:
			begin
				if (val[31:0]==32'd0) begin
					thread_probability[0] <= 8'h1F;
					thread_probability[1] <= 8'h1F;
					thread_probability[2] <= 8'h1F;
					thread_probability[3] <= 8'h1F;
					thread_probability[4] <= 8'h1F;
					thread_probability[5] <= 8'h1F;
					thread_probability[6] <= 8'h1F;
					thread_probability[7] <= 8'h1F;
				end
				else begin
					thread_probability[0] <= val[7:4];
					thread_probability[1] <= val[15:8];
					thread_probability[2] <= val[23:16];
					thread_probability[3] <= val[31:24];
					thread_probability[4] <= val[39:32];
					thread_probability[5] <= val[47:40];
					thread_probability[6] <= val[55:48];
					thread_probability[7] <= val[63:56];
				end
			end
		16'h3080: sr_stack[0] <= val[31:0];
		Qupls5_pkg::CSR_MEPC:	pc_stack[0] <= val;
		16'b0011000000110???:	kernel_vectors[regno[2:0]] <= val;
		16'b0010000000110???:	kernel_vectors[regno[2:0]] <= val;
		16'b0001000000110???:	kernel_vectors[regno[2:0]] <= val;
		16'b0011000000111???:	syscall_vectors[regno[2:0]] <= val;
		16'b0010000000111???:	syscall_vectors[regno[2:0]] <= val;
		16'b0001000000111???:	syscall_vectors[regno[2:0]] <= val;
		Qupls5_pkg::CSR_VCFG_NUM:	vcfg_num <= val;
		Qupls5_pkg::CSR_VCFG_CAT:	vcfg_cat <= val;
		/*
		CSR_SCRATCH:	scratch[regno[13:12]] <= val;
		CSR_MCR0:		cr0 <= val;
		CSR_PTBR:		ptbr <= val;
		CSR_HMASK:	hmask <= val;
		CSR_SEMA:		sema <= val;
		CSR_KEYS:		keys2[regno[0]] <= val;
//		CSR_FSTAT:	fpscr <= val;
		CSR_MBADADDR:	badaddr[regno[13:12]] <= val;
		CSR_CAUSE:	cause[regno[13:12]] <= val[11:0];
		CSR_MTVEC:	tvec[regno[1:0]] <= val;
		CSR_MPLSTACK:	plStack <= val;
		CSR_MPMSTACK:	pmStack <= val;
		CSR_MVSTEP:	estep <= val;
		CSR_MVTMP:	begin new_vtmp <= val; ld_vtmp <= TRUE; end
//		CSR_DSP:	dsp <= val;
		CSR_MTIME:	begin wc_time_dat <= val; ld_time <= TRUE; end
		CSR_MTIMECMP:	begin clr_wc_time_irq <= TRUE; mtimecmp <= val; end
		CSR_MSTATUS:	status[3] <= val;
		CSR_MTCB:	tcbptr <= val;
//		CSR_DSTUFF0:	stuff0 <= val;
//		CSR_DSTUFF1:	stuff1 <= val;
		*/
		default:	;
		endcase
	end
end
endtask

task tWriteCapCSR;
input uc64_capability_t val;
input [15:0] regno;
begin
	if (Qupls5_pkg::operating_mode_t'(regno[13:12]) <= cr0.om) begin
		casez(regno[15:0])
		Qupls5_pkg::CSR_MEPC:	pc_stack[0].cap <= val;
		16'b0011000000110???:	kernel_vectors[regno[2:0]].cap <= val;
		16'b0010000000110???:	kernel_vectors[regno[2:0]].cap <= val;
		16'b0001000000110???:	kernel_vectors[regno[2:0]].cap <= val;
		16'b0011000000111???:	syscall_vectors[regno[2:0]].cap <= val;
		16'b0010000000111???:	syscall_vectors[regno[2:0]].cap <= val;
		16'b0001000000111???:	syscall_vectors[regno[2:0]].cap <= val;
		default:	;
		endcase
	end
end
endtask

task tSetbitCSR;
input value_t val;
input [15:0] regno;
begin
	if (Qupls5_pkg::operating_mode_t'(regno[13:12]) <= cr0.om) begin
		casez(regno[15:0])
		Qupls5_pkg::CSR_SR:
			begin
				cr0 <= cr0 | val;
				irq_downcount_base <= 4'd8;
			end
		/*
		CSR_MCR0:			cr0[val[5:0]] <= 1'b1;
		CSR_SEMA:			sema[val[5:0]] <= 1'b1;
		CSR_MPMSTACK:	pmStack <= pmStack | val;
		CSR_MSTATUS:	status[3] <= status[3] | val;
		*/
		default:	;
		endcase
	end
end
endtask

task tClrbitCSR;
input value_t val;
input [15:0] regno;
begin
	if (Qupls5_pkg::operating_mode_t'(regno[13:12]) <= cr0.om) begin
		casez(regno[15:0])
		Qupls5_pkg::CSR_SR:
			begin
				cr0 <= cr0 & ~val;
				irq_downcount_base <= 4'd8;
			end
		/*
		CSR_MCR0:			cr0[val[5:0]] <= 1'b0;
		CSR_SEMA:			sema[val[5:0]] <= 1'b0;
		CSR_MPMSTACK:	pmStack <= pmStack & ~val;
		CSR_MSTATUS:	status[3] <= status[3] & ~val;
		*/
		default:	;
		endcase
	end
end
endtask

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// Exception processing tasks.
//
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -

task tProcessExc;
input rob_ndx_t id;
input [4:0] retpc;
input [2:0] uop_num;
integer nn;
begin
/*
	//vecno = rob[id].imm ? rob[id].a0[8:0] : rob[id].a1[8:0];
	//vecno <= rob[id].exc;
	for (nn = 1; nn < ISTACK_DEPTH; nn = nn + 1)
		sr_stack[nn] <= sr_stack[nn-1];
	sr_stack[0] <= cr0;
	for (nn = 1; nn < ISTACK_DEPTH; nn = nn + 1)
		pc_stack[nn] <= pc_stack[nn-1];
	pc_stack[0] <= pgh[rob[id]].ip;
	pc_stack[0].cap.offset <= pc_stack[0].cap.offset + {{64{retpc[4]}},retpc};
	cr0.pl <= 8'hFF;
	cr0.om <= Qupls5_pkg::fnNextOm(cr0.om);
	excir <= rob[id].op;
	excid <= id;
	excmissgrp <= rob[id].pghn;
	excmiss <= FALSE;
	csr_carry_mod <= rob[id].op.carry_mod;
	// excmisspc.pc <= {kvec[cr0.dbg ? 4 : 3][$bits(pc_address_t)-1:8] + 4'd10,8'h0};
	if (rob[id].op.ssm) begin
		cr0.ssm <= FALSE;
		ssm_flag <= FALSE;
		excmisspc.cap <= kernel_vectors[cr0.dbg ? 3'd4:{1'b0,Qupls5_pkg::fnNextOm(cr0.om)}];
		excmiss <= TRUE;
//		excmisspc.pc <= {kvec[cr0.dbg ? 4 : nom][$bits(pc_address_t)-1:8] + 4'd1,8'h0};
//		excmiss <= TRUE;
	end
	else if (rob[id].op.decbus.sys) begin
		case(rob[id].op.decbus.Rd)
		6'h00,6'h20: excmisspc.cap.offset <= rob[id].brtgt - excmisspc.cap.base;
		6'h01,6'h21: excmisspc.cap.offset <= rob[id].brtgt - excmisspc.cap.base;
		6'h02,6'h22:	excmisspc.cap <= syscall_vectors[{1'b0,Qupls5_pkg::fnNextOm(cr0.om)}];
		6'h03,6'h23:	excmisspc.cap <= kernel_vectors[{1'b0,Qupls5_pkg::fnNextOm(cr0.om)}];
		default:	excmisspc.cap <= kernel_vectors[{1'b0,Qupls5_pkg::fnNextOm(cr0.om)}];
		endcase
		excmiss <= TRUE;
	end
	else begin
		excmisspc.cap <= kernel_vectors[{1'b0,Qupls5_pkg::fnNextOm(cr0.om)}];
		excmiss <= TRUE;
		//excmisspc.pc <= {kvec[cr0.dbg ? 4 : nom][$bits(pc_address_t)-1:8] + 4'd13,8'h0};
		//excmiss <= TRUE;
	end
//		excmisspc <= {avec[$bits(pc_address_t)-1:16] + vecno,3'h0};
*/
end
endtask

// HWI processing
// Since interrupts immediately change the IP at the fetch stage there is no
// need to vector here unless the wrong vector was used due to a change in 
// the operating mode.

task tProcessHwi;
input rob_ndx_t id;
input [2:0] uop_num;
input [3:0] opt;
integer nn;
begin
	case(opt)
	4'b0000:	;
	4'b0001,4'b0010,4'b0011:
		begin
			for (nn = 1; nn < ISTACK_DEPTH; nn = nn + 1)
				sr_stack[nn] <= sr_stack[nn-1];
			sr_stack[0] <= cr0;
			for (nn = 1; nn < ISTACK_DEPTH; nn = nn + 1)
				pc_stack[nn] <= pc_stack[nn-1];
			pc_stack[0] <= pgh[rob[id]].ip;
			pc_stack[0].cap.offset <= pc_stack[0].cap.offset + {{64{rob[id].eip_offs[4]}},rob[id].eip_offs};
			cr0.pl <= 8'hFF;
			cr0.om <= Qupls5_pkg::fnNextOm(cr0.om);
			csr_carry_mod <= rob[id].op.carry_mod;
			if (opt[1]) begin
				cr0.ipl <= pgh[rob[id].pghn_irq].irq.level;
				cr0.ssm <= FALSE;
				ssm_flag <= FALSE;
				irq_resolved <= TRUE;
				if (rob[id].op.uop.ip != kernel_vectors[cr0.dbg ? 3'd4 : {1'b0,Qupls5_pkg::fnNextOm(cr0.om)}]) begin
					excmiss <= TRUE;
					excmisspc.cap.offset <= kernel_vectors[cr0.dbg ? 3'd4 : {1'b0,Qupls5_pkg::fnNextOm(cr0.om)}];//[$bits(pc_address_t)-1:8] + 4'd11,8'h0};
					excmisspc.stream <= new_stream[rob[id].op.uop.stream.thread].stream;
					alloc_irq_stream <= TRUE;
				end
			end
			else if (opt[0]) begin
				cr0.ipl <= pgh[rob[id].pghn_irq].irq.level;
				cr0.ssm <= FALSE;
				ssm_flag <= FALSE;
				irq_resolved <= TRUE;
				if (rob[id].op.uop.ip != kernel_vectors[cr0.dbg ? 3'd4 : {1'b0,Qupls5_pkg::fnNextOm(cr0.om)}]) begin
					excmiss <= TRUE;
					excmisspc.cap.offset <= kernel_vectors[cr0.dbg ? 3'd4 : {1'b0,Qupls5_pkg::fnNextOm(cr0.om)}];//[$bits(pc_address_t)-1:8] + 4'd11,8'h0};
					excmisspc.stream <= new_stream[rob[id].op.uop.stream.thread].stream;
					alloc_irq_stream <= TRUE;
				end
			end
		end
	// If interrupt turned out to be disabled reload the IRQ at the fetch stage,
	// but only after loading some other instructions. Put the irq on a queue for
	// later processing. Note that the interrupt enable level has been set to
	// disable further interrupts. So, instruction fetch should be able to 
	// continue with the desired stream.
	// Instruction was valid, but interrupts were disabled.
	4'b0100:
		begin
			irq_wr_en <= TRUE;
			irq2_din <= pgh[rob[id].pghn_irq].irq;
			irq_downcount <= irq_downcount_base;
			irq_downcount_base <= {irq_downcount_base,1'b0} | 8'd8;
			excir <= rob[id].op;
			excid <= id;
			excmissgrp <= rob[id].pghn;
			excmisspc.cap <= pgh[rob[id]].ip;
			excmisspc.cap.offset <= rob[id].op.uop.ip - {rob[id].op.uop.has_prefix,2'b00};
			excmiss <= TRUE;
			irq_resolved <= TRUE;
			set_pending_ipl <= TRUE;
			next_pending_ipl <= pgh[rob[id].pghn_irq].old_ipl;	// restore IPL
			cr0.ipl <= pgh[rob[id].pghn_irq].old_ipl;
			if (irq_downcount_base[7])
				tProcessExc(id,rob[id].eip_offs,rob[id].op.uop.num);
		end
	// If the instruction got invalidated (eg branch) there is not an easy way to
	// know what address a hardware interrupt should change flow to. So,
	// just put the interrupt into a FIFO to be redone later.
	// The branch will have already reset the fetch pointer.
	4'b1000:
		begin
			irq_wr_en <= TRUE;
			irq2_din <= pgh[rob[id].pghn_irq].irq;
			irq_downcount <= irq_downcount_base;
			irq_downcount_base <= {irq_downcount_base,1'b0} | 8'd8;
			irq_resolved <= TRUE;
			set_pending_ipl <= TRUE;
			next_pending_ipl <= pgh[rob[id].pghn_irq].old_ipl;	// restore IPL
			cr0.ipl <= pgh[rob[id].pghn_irq].old_ipl;
			if (irq_downcount_base[7])
				tProcessExc(id,rob[id].eip_offs,rob[id].op.uop.num);
		end
	default:	;
	endcase
end
endtask

// tRex needs updates, sb micro_op not instruction.
task tRex;
input rob_ndx_t id;
input Qupls5_pkg::ex_instruction_t ir;
begin
	if (cr0.om > ir.ins[9:8]) begin
		cr0.om <= Qupls5_pkg::operating_mode_t'(ir.ins[9:8]);
		excid <= id;
		excmissgrp <= rob[id].pghn;
		excmiss <= TRUE;
		/*
		if (cause[3][7:0] < 8'd16)
			excmisspc.pc <= {kvec[ir.ins[9:8]][$bits(pc_address_t)-1:4] + cause[3][3:0],4'h0};
		else
			excmisspc.pc <= {kvec[ir.ins[9:8]][$bits(pc_address_t)-1:4] + 4'd13,4'h0};
		*/
	end
end
endtask

task tProcessEret;
input twoup;
input restore_ssm;
integer nn;
begin
	excret <= TRUE;
	err_mask <= 64'd0;
	cr0 <= sr_stack[0];
	irq_downcount_base <= 8'd8;
	if (!restore_ssm)
		cr0.ssm <= 1'b0;
	for (nn = 0; nn < ISTACK_DEPTH-1; nn = nn + 1)
		sr_stack[nn] <= sr_stack[nn+1];
	set_pending_ipl <= TRUE;
	next_pending_ipl <= sr_stack[0].ipl;
	for (nn = 0; nn < ISTACK_DEPTH-1; nn = nn + 1)
		pc_stack[nn] <=	pc_stack[nn+1];
	exc_ret_pc <= pc_stack[0];
	exc_ret_carry_mod <= csr_carry_mod;
	csr_carry_mod <= 32'd0;
end
endtask


/* Searches the ROB backwards up to seven instructions looking for a predicate.
	 If no predicate is found, then the predBit is marked TRUE allowing the 
	 instruction to issue if other args are valid. Otherwise if there is a
	 predicate, then the predBit will only be marked true if the predicate
	 was true. Otherwise once the pred instruction has resolved the valid bit
	 of instructions in the predicate window will be set according to the status
	 of the predicate.
*/
task tSetPredBit;
input rob_ndx_t ndx;
rob_ndx_t m1;
rob_ndx_t m2;
rob_ndx_t m3;
rob_ndx_t m4;
rob_ndx_t m5;
rob_ndx_t m6;
rob_ndx_t m7;
rob_ndx_t m8;
begin
	if (Qupls5_pkg::SUPPORT_PRED) begin
		m1 = (ndx + Qupls5_pkg::ROB_ENTRIES - 1) % Qupls5_pkg::ROB_ENTRIES;
		m2 = (ndx + Qupls5_pkg::ROB_ENTRIES - 2) % Qupls5_pkg::ROB_ENTRIES;
		m3 = (ndx + Qupls5_pkg::ROB_ENTRIES - 3) % Qupls5_pkg::ROB_ENTRIES;
		m4 = (ndx + Qupls5_pkg::ROB_ENTRIES - 4) % Qupls5_pkg::ROB_ENTRIES;
		m5 = (ndx + Qupls5_pkg::ROB_ENTRIES - 5) % Qupls5_pkg::ROB_ENTRIES;
		m6 = (ndx + Qupls5_pkg::ROB_ENTRIES - 6) % Qupls5_pkg::ROB_ENTRIES;
		m7 = (ndx + Qupls5_pkg::ROB_ENTRIES - 7) % Qupls5_pkg::ROB_ENTRIES;
		m8 = (ndx + Qupls5_pkg::ROB_ENTRIES - 8) % Qupls5_pkg::ROB_ENTRIES;
		if (rob[m1].op.uop.stream==rob[ndx].op.uop.stream && rob[m1].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m1].op.decbus.pred) begin
			if (rob[m1].op.decbus.pred_mask[1:0]==2'd0) begin
				rob[ndx].pred_bit <= TRUE;
				rob[ndx].pred_bitv <= VAL;
			end
			else if (rob[m1].done==2'b11 && rob[m1].op.decbus.pred_mask[1:0]!=2'b00) begin
				tInvalidateQE(ndx);
			end
		end
		else if (rob[m2].op.uop.stream==rob[ndx].op.uop.stream && rob[m2].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m2].op.decbus.pred && Qupls5_pkg::PRED_SHADOW > 1) begin
			if (rob[m2].op.decbus.pred_mask[3:2]==2'd0) begin
				rob[ndx].pred_bit <= TRUE;
				rob[ndx].pred_bitv <= VAL;
			end
			else if (rob[m2].done==2'b11 && rob[m2].op.decbus.pred_mask[3:2]!=2'b00) begin
				tInvalidateQE(ndx);
			end
		end
		else if (rob[m3].op.uop.stream==rob[ndx].op.uop.stream && rob[m3].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m3].op.decbus.pred && Qupls5_pkg::PRED_SHADOW > 2) begin
			if (rob[m3].op.decbus.pred_mask[5:4]==2'd0) begin
				rob[ndx].pred_bit <= TRUE;
				rob[ndx].pred_bitv <= VAL;
			end
			else if (rob[m3].done==2'b11 && rob[m3].op.decbus.pred_mask[5:4]!=2'b00) begin
				tInvalidateQE(ndx);
			end
		end
		else if (rob[m4].op.uop.stream==rob[ndx].op.uop.stream && rob[m4].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m4].op.decbus.pred && Qupls5_pkg::PRED_SHADOW > 3) begin
			if (rob[m4].op.decbus.pred_mask[7:6]==2'd0) begin
				rob[ndx].pred_bit <= TRUE;
				rob[ndx].pred_bitv <= VAL;
			end
			else if (rob[m4].done==2'b11 && rob[m4].op.decbus.pred_mask[7:6]!=2'b00) begin
				tInvalidateQE(ndx);
			end
		end
		else if (rob[m5].op.uop.stream==rob[ndx].op.uop.stream && rob[m5].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m5].op.decbus.pred && Qupls5_pkg::PRED_SHADOW > 4) begin
			if (rob[m5].op.decbus.pred_mask[9:8]==2'd0) begin
				rob[ndx].pred_bit <= TRUE;
				rob[ndx].pred_bitv <= VAL;
			end
			else if (rob[m5].done==2'b11 && rob[m5].op.decbus.pred_mask[9:8]!=2'b00) begin
				tInvalidateQE(ndx);
			end
		end
		else if (rob[m6].op.uop.stream==rob[ndx].op.uop.stream && rob[m6].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m6].op.decbus.pred && Qupls5_pkg::PRED_SHADOW > 5) begin
			if (rob[m6].op.decbus.pred_mask[11:10]==2'd0) begin
				rob[ndx].pred_bit <= TRUE;
				rob[ndx].pred_bitv <= VAL;
			end
			else if (rob[m6].done==2'b11 && rob[m6].op.decbus.pred_mask[11:10]!=2'b00) begin
				tInvalidateQE(ndx);
			end
		end
		else if (rob[m7].op.uop.stream==rob[ndx].op.uop.stream && rob[m6].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m7].op.decbus.pred && Qupls5_pkg::PRED_SHADOW > 6) begin
			if (rob[m7].op.decbus.pred_mask[13:12]==2'd0) begin
				rob[ndx].pred_bit <= TRUE;
				rob[ndx].pred_bitv <= VAL;
			end
			else if (rob[m7].done==2'b11 && rob[m7].op.decbus.pred_mask[13:12]!=2'b00) begin
				tInvalidateQE(ndx);
			end
		end
		else if (rob[m8].op.uop.stream==rob[ndx].op.uop.stream && rob[m8].op.uop.seqnum < rob[ndx].op.uop.seqnum) begin
			rob[ndx].pred_bit <= TRUE;
			rob[ndx].pred_bitv <= VAL;
		end
	end
	else begin
		rob[ndx].pred_bit <= TRUE;
		rob[ndx].pred_bitv <= VAL;
	end
end
endtask

/* Clears the predicate mask and sets all the predicate bits valid and true
	for all instructions in the predicate's shadow. Used when a branch is done
	in the predicate shadow.
*/
task tClearPredMask;
input rob_ndx_t ndx;
rob_ndx_t m1;
rob_ndx_t m2;
rob_ndx_t m3;
rob_ndx_t m4;
rob_ndx_t m5;
rob_ndx_t m6;
rob_ndx_t m7;
rob_ndx_t m8;
begin
	if (Qupls5_pkg::SUPPORT_PRED) begin
		m1 = (ndx + Qupls5_pkg::ROB_ENTRIES - 1) % Qupls5_pkg::ROB_ENTRIES;
		m2 = (ndx + Qupls5_pkg::ROB_ENTRIES - 2) % Qupls5_pkg::ROB_ENTRIES;
		m3 = (ndx + Qupls5_pkg::ROB_ENTRIES - 3) % Qupls5_pkg::ROB_ENTRIES;
		m4 = (ndx + Qupls5_pkg::ROB_ENTRIES - 4) % Qupls5_pkg::ROB_ENTRIES;
		m5 = (ndx + Qupls5_pkg::ROB_ENTRIES - 5) % Qupls5_pkg::ROB_ENTRIES;
		m6 = (ndx + Qupls5_pkg::ROB_ENTRIES - 6) % Qupls5_pkg::ROB_ENTRIES;
		m7 = (ndx + Qupls5_pkg::ROB_ENTRIES - 7) % Qupls5_pkg::ROB_ENTRIES;
		m8 = (ndx + Qupls5_pkg::ROB_ENTRIES - 8) % Qupls5_pkg::ROB_ENTRIES;
		if (rob[m1].op.uop.stream==rob[ndx].op.uop.stream && rob[m1].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m1].op.decbus.pred) begin
			rob[m1].op.decbus.pred_mask <= 14'd0;
		end
		else if (rob[m2].op.uop.stream==rob[ndx].op.uop.stream && rob[m2].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m2].op.decbus.pred && Qupls5_pkg::PRED_SHADOW > 1) begin
			rob[m1].pred_bit <= TRUE;
			rob[m1].pred_bitv <= VAL;
			rob[m2].op.decbus.pred_mask <= 14'd0;
		end
		else if (rob[m3].op.uop.stream==rob[ndx].op.uop.stream && rob[m3].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m3].op.decbus.pred && Qupls5_pkg::PRED_SHADOW > 2) begin
			rob[m1].pred_bit <= TRUE;
			rob[m1].pred_bitv <= VAL;
			rob[m2].pred_bit <= TRUE;
			rob[m2].pred_bitv <= VAL;
			rob[m3].op.decbus.pred_mask <= 14'd0;
		end
		else if (rob[m4].op.uop.stream==rob[ndx].op.uop.stream && rob[m4].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m4].op.decbus.pred && Qupls5_pkg::PRED_SHADOW > 3) begin
			rob[m1].pred_bit <= TRUE;
			rob[m1].pred_bitv <= VAL;
			rob[m2].pred_bit <= TRUE;
			rob[m2].pred_bitv <= VAL;
			rob[m3].pred_bit <= TRUE;
			rob[m3].pred_bitv <= VAL;
			rob[m4].op.decbus.pred_mask <= 14'd0;
		end
		else if (rob[m5].op.uop.stream==rob[ndx].op.uop.stream && rob[m5].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m5].op.decbus.pred && Qupls5_pkg::PRED_SHADOW > 4) begin
			rob[m1].pred_bit <= TRUE;
			rob[m1].pred_bitv <= VAL;
			rob[m2].pred_bit <= TRUE;
			rob[m2].pred_bitv <= VAL;
			rob[m3].pred_bit <= TRUE;
			rob[m3].pred_bitv <= VAL;
			rob[m4].pred_bit <= TRUE;
			rob[m4].pred_bitv <= VAL;
			rob[m5].op.decbus.pred_mask <= 14'd0;
		end
		else if (rob[m6].op.uop.stream==rob[ndx].op.uop.stream && rob[m6].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m6].op.decbus.pred && Qupls5_pkg::PRED_SHADOW > 5) begin
			rob[m1].pred_bit <= TRUE;
			rob[m1].pred_bitv <= VAL;
			rob[m2].pred_bit <= TRUE;
			rob[m2].pred_bitv <= VAL;
			rob[m3].pred_bit <= TRUE;
			rob[m3].pred_bitv <= VAL;
			rob[m4].pred_bit <= TRUE;
			rob[m4].pred_bitv <= VAL;
			rob[m5].pred_bit <= TRUE;
			rob[m5].pred_bitv <= VAL;
			rob[m6].op.decbus.pred_mask <= 14'd0;
		end
		else if (rob[m7].op.uop.stream==rob[ndx].op.uop.stream && rob[m7].op.uop.seqnum < rob[ndx].op.uop.seqnum && rob[m7].op.decbus.pred && Qupls5_pkg::PRED_SHADOW > 6) begin
			rob[m1].pred_bit <= TRUE;
			rob[m1].pred_bitv <= VAL;
			rob[m2].pred_bit <= TRUE;
			rob[m2].pred_bitv <= VAL;
			rob[m3].pred_bit <= TRUE;
			rob[m3].pred_bitv <= VAL;
			rob[m4].pred_bit <= TRUE;
			rob[m4].pred_bitv <= VAL;
			rob[m5].pred_bit <= TRUE;
			rob[m5].pred_bitv <= VAL;
			rob[m6].pred_bit <= TRUE;
			rob[m6].pred_bitv <= VAL;
			rob[m7].op.decbus.pred_mask <= 14'd0;
		end
	end
end
endtask

// Search for the branch destination following the branch (forward search). If
// the branch destination is found in the ROB within six instructions, then
// predicate: mark the instructions as copy targets (done above)
// Note the stream must match as well as the IP.

task tGetSkipList;
input rob_ndx_t ndx;
output reg fnd;
output Qupls5_pkg::rob_bitmask_t skip_list;
output rob_ndx_t m1a;
output rob_ndx_t dst;
rob_ndx_t p1;
rob_ndx_t m1;
rob_ndx_t m2;
rob_ndx_t m3;
rob_ndx_t m4;
rob_ndx_t m5;
rob_ndx_t m6;
rob_ndx_t m7;
rob_ndx_t m8;
reg [2:0] found;
rob_ndx_t dst1;
integer nn;
begin
	skip_list <= {Qupls5_pkg::ROB_ENTRIES{1'b0}};
	found = 3'd0;
	p1 = (ndx + Qupls5_pkg::ROB_ENTRIES - 1) % Qupls5_pkg::ROB_ENTRIES;
	m1 = (ndx + 1) % Qupls5_pkg::ROB_ENTRIES;
	m2 = (ndx + 2) % Qupls5_pkg::ROB_ENTRIES;
	m3 = (ndx + 3) % Qupls5_pkg::ROB_ENTRIES;
	m4 = (ndx + 4) % Qupls5_pkg::ROB_ENTRIES;
	m5 = (ndx + 5) % Qupls5_pkg::ROB_ENTRIES;
	m6 = (ndx + 6) % Qupls5_pkg::ROB_ENTRIES;
	m7 = (ndx + 7) % Qupls5_pkg::ROB_ENTRIES;
	m8 = (ndx + 8) % Qupls5_pkg::ROB_ENTRIES;
	dst <= p1;	// the last ROB entry it could be
	if (rob[m1].op.uop.seqnum > rob[ndx].op.uop.seqnum && rob[m1].op.uop.stream==rob[ndx].op.uop.stream && rob[m1].op.uop.ip == rob[ndx].brtgt && rob[m1].op.uop.stream==rob[ndx].op.uop.stream)
		found = 3'd1;
	else if (rob[m2].op.uop.seqnum > rob[ndx].op.uop.seqnum && rob[m2].op.uop.stream==rob[ndx].op.uop.stream && rob[m2].op.uop.ip == rob[ndx].brtgt && rob[m2].op.uop.stream==rob[ndx].op.uop.stream)
		found = 3'd2;
	else if (rob[m3].op.uop.seqnum > rob[ndx].op.uop.seqnum && rob[m3].op.uop.stream==rob[ndx].op.uop.stream && rob[m3].op.uop.ip == rob[ndx].brtgt && rob[m3].op.uop.stream==rob[ndx].op.uop.stream)
		found = 3'd3;
	else if (rob[m4].op.uop.seqnum > rob[ndx].op.uop.seqnum && rob[m4].op.uop.stream==rob[ndx].op.uop.stream && rob[m4].op.uop.ip == rob[ndx].brtgt && rob[m4].op.uop.stream==rob[ndx].op.uop.stream)
		found = 3'd4;
	else if (rob[m5].op.uop.seqnum > rob[ndx].op.uop.seqnum && rob[m5].op.uop.stream==rob[ndx].op.uop.stream && rob[m5].op.uop.ip == rob[ndx].brtgt && rob[m5].op.uop.stream==rob[ndx].op.uop.stream)
		found = 3'd5;
	else if (rob[m6].op.uop.seqnum > rob[ndx].op.uop.seqnum && rob[m6].op.uop.stream==rob[ndx].op.uop.stream && rob[m6].op.uop.ip == rob[ndx].brtgt && rob[m6].op.uop.stream==rob[ndx].op.uop.stream)
		found = 3'd6;

	case(found)
	3'd0:	dst1 = m1;
	3'd1:	dst1 = m2;
	3'd2:	dst1 = m3;
	3'd3:	dst1 = m4;
	3'd4:	dst1 = m5;
	3'd5:	dst1 = m6;
	3'd6:	dst1 = m7;
	3'd7:	dst1 = m8;
	endcase
	m1a <= m1;
	dst <= dst1;
	fnd <= |found;
	foreach (rob[nn])
		if (rob[nn].op.uop.seqnum > rob[ndx].op.uop.seqnum && rob[nn].op.uop.stream==rob[ndx].op.uop.stream && rob[nn].op.uop.seqnum < rob[dst1].op.uop.seqnum)
			skip_list[nn] <= 1'b1;
end
endtask

task tMoveIRQToInstructionStart;
input rob_ndx_t ndx;
integer kk;
rob_ndx_t ih;
begin
	ih = (ndx + Qupls5_pkg::ROB_ENTRIES - rob[ndx].op.uop.num) % Qupls5_pkg::ROB_ENTRIES;
	if (ih != ndx && rob[ih].op.uop.seqnum < rob[ndx].op.uop.seqnum) begin
//		rob[ih].v <= 5'd0;							// instruction is no longer valid.
		rob[ih].done <= 2'b11;
		rob[ih].op.hwi <= TRUE;
		rob[ih].pghn_irq <= rob[ndx].pghn_irq;
		rob[ndx].op.hwi <= FALSE;
	end
end
endtask

// A look-back is made for only up to five micro-ops. Most instructions have
// fewer micro-ops and searching cost LUTs. If the lead micro-op has not been
// found, the last micro-op searched is marked as interrupted. The interrupt
// will be deferred again later until finally the first micro-op of an
// instruction is found.

task tDeferToNextInstruction;
input rob_ndx_t ndx;
integer kk;
rob_ndx_t m1;
rob_ndx_t m2;
rob_ndx_t m3;
rob_ndx_t m4;
rob_ndx_t m5;
rob_ndx_t m6;
rob_ndx_t ih;
reg inv;
begin
	inv = FALSE;
	m1 = (ndx + Qupls5_pkg::ROB_ENTRIES + 1) % Qupls5_pkg::ROB_ENTRIES;
	m2 = (ndx + Qupls5_pkg::ROB_ENTRIES + 2) % Qupls5_pkg::ROB_ENTRIES;
	m3 = (ndx + Qupls5_pkg::ROB_ENTRIES + 3) % Qupls5_pkg::ROB_ENTRIES;
	m4 = (ndx + Qupls5_pkg::ROB_ENTRIES + 4) % Qupls5_pkg::ROB_ENTRIES;
	m5 = (ndx + Qupls5_pkg::ROB_ENTRIES + 5) % Qupls5_pkg::ROB_ENTRIES;
	m6 = (ndx + Qupls5_pkg::ROB_ENTRIES + 6) % Qupls5_pkg::ROB_ENTRIES;
	//m7 = (ndx + Qupls5_pkg::ROB_ENTRIES + 7) % Qupls5_pkg::ROB_ENTRIES;
	if (rob[m1].op.uop.lead && rob[m1].op.uop.seqnum > rob[ndx].op.uop.seqnum) begin
		ih = m1;
		inv = TRUE;
	end
	else if (rob[m2].op.uop.lead && rob[m2].op.uop.seqnum > rob[ndx].op.uop.seqnum) begin
		ih = m2;
		inv = TRUE;
	end
	else if (rob[m3].op.uop.lead && rob[m3].op.uop.seqnum > rob[ndx].op.uop.seqnum) begin
		ih = m3;
		inv = TRUE;
	end
	else if (rob[m4].op.uop.lead && rob[m4].op.uop.seqnum > rob[ndx].op.uop.seqnum) begin
		ih = m4;
		inv = TRUE;
	end
	// Cannot find lead micro-op, must not be queued yet. Select tail position as
	// place for interrupt. It may be moved again later.
	else
		ih = m5;//(tails[0] + Qupls5_pkg::ROB_ENTRIES - 1) % Qupls5_pkg::ROB_ENTRIES;
	if (ih != ndx) begin
		rob[ih].op.hwi <= TRUE;
		// If the lead instruction was found, invalidate it.
		if (inv) begin
//			rob[ih].v <= 5'd0;
			rob[ih].done <= 2'b11;
		end
		rob[ndx].op.hwi <= FALSE;
		rob[ih].pghn_irq <= rob[ndx].pghn_irq;
	end
end
endtask

// Clear any sync dependencies, used when a sync instruction commits.

task tClearSyncDep;
input rob_ndx_t ndx;
integer nn;
begin
	foreach (rob[nn]) begin
		if (rob[nn].sync_depv && rob[nn].sync_dep==ndx)
			rob[nn].sync_depv <= INV;
	end
end
endtask

task tCmt;
input integer cmtrel;
input rob_ndx_t n46;
begin
	// Same conditions as for rename stage
	cmtav[cmtrel] <= rob[n46].op.uop.dst & ~rob[n46].op.decbus.move;// & rob[n46].v;
	cmtaiv[cmtrel] <= rob[n46].v==INV;
	cmtaa[cmtrel] <= rob[n46].op.decbus.Rd;
	cmtap[cmtrel] <= rob[n46].op.nRd;
	cmta_cp[cmtrel] <= rob[n46].op.uop.checkpoint;
	cmtaval[cmtrel] <= 64'd0;
	// Advance state machine.
	rob[n46].cmt <= 2'b11;
end
endtask

// Commit logic the same for every head.

task tCommits;
input integer head;
input rob_ndx_t ndx;
begin
//	tInvalidateQE(ndx);
	if (sync_ndx==ndx)
		sync_ndxv = INV;
	if (fc_ndx==ndx)
		fc_ndxv = INV;
	if (rob[ndx].op.decbus.sync)
		tClearSyncDep(ndx);
	if (rob[ndx].v)
		rob[ndx].cmt <= 2'b01;//rob[ndx].v;
	if (rob[ndx].lsq)
		tInvalidateLSQ(head, ndx, FALSE, rob[ndx].v, value_zero);
end
endtask

task tSetROBDone;
input Qupls5_pkg::reservation_station_entry_t rse;
input takb;
input cpu_types_pkg::value_t val;
begin
	if (rse.v) begin
		// Captures only the first exception of a vector instruction.
		if (!rob[rse.rndx].excv) begin
	  	rob[ rse.rndx ].exc <= rse.exc;
	  	rob[ rse.rndx ].excv <= rse.exc != Qupls5_pkg::FLT_NONE;
		end
		if (((rse.vcount==0 || VECTOR_STRATEGY==0) && !rse.mem) || rse.exc) begin
	    rob[ rse.rndx ].nan <= rse.nan;
	    // Not done until the write is also done, set above.
	    if (~|rse.we) begin
				rob[ rse.rndx ].done[1] <= TRUE;
				rob[ rse.rndx ].done[0] <= TRUE;
				rob[ rse.rndx ].out <= {FALSE,FALSE};
			end
			else begin
				pending_done[rse.rndx] <= TRUE;
			end
	    rob[ rse.rndx ].takb <= takb;
  	end
//    if (rob[rse.rndx].op.decbus.pred)
//    	pred_buf[rob[rse.rndx].op.uop.stream.stream] <= val;
	end
end
endtask

task tSetROBMemDone;
input integer n;
input Qupls5_pkg::dram_work_t dram_work;
input Qupls5_pkg::dram_oper_t dram_oper;
input Qupls5_pkg::cause_code_t cause;
input [1:0] done;
begin
	if (!rob[ dram_work.rndx ].excv) begin
  	rob[ dram_work.rndx ].exc <= cause;
  	rob[ dram_work.rndx ].excv <= cause!=Qupls5_pkg::FLT_NONE;
	end
  rob[ dram_work.rndx ].out <= {INV,INV};
  rob[ dram_work.rndx ].done <= done;
`ifndef SYNTHESIS  
	if (done==2'b11)
		rob[dram_work.rndx].load_data <= dram_oper.oper.val;
  else
  	tIncLSQAddr(n, dram_work.rndx);
`else
	if (done!=2'b11)
  	tIncLSQAddr(n, dram_work.rndx);
`endif
end
endtask

endmodule
