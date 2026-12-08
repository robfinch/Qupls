`timescale 1ns / 10ps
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
// ============================================================================

// Comment out to remove the sigmoid approximate function
//`define SIGMOID	1

// Machine width.
// 4 is the only setting (under construction)
localparam MWIDTH = 4;

// COMMIT_WIDTH may be set to 1 to 4. Reducing the commit width will reduce
// the maximum number of instructions committed in a cycle and save some
// logic at a cost of performance. The branch predictor logic only supports
// up to four instructions at a time.
localparam COMMIT_WIDTH = 4;

// Number of threads supported. (Under construction < 5)
localparam THREADS = 1;

// Number of streams of execution. Alternate branch paths create streams.
localparam XSTREAMS = 8;

// Number of levels of branches that can be speculated across.
localparam BRANCH_LEVELS = 8;

localparam IP_REG = 8'd63;

// Number of operands (including destination) a micro-op can have.
localparam NOPER = 5;

// Length of a vector register in bits.
localparam VLEN = 256;
localparam VREGS = (VLEN/$bits(cpu_types_pkg::value_t))*16;
localparam VPREGS = VREGS*4;

`define L1CacheLines	1024
`define L1CacheLineSize		256

`define L1ICacheLineSize	256
`define L1ICacheLines	1024
`define L1ICacheWays 4

`define L1DCacheWays 4

localparam SUPPORT_4B_PTE = 1'b0;
localparam SUPPORT_8B_PTE = 1'b1;
localparam SUPPORT_16B_PTE = 1'b0;
localparam SUPPORT_TLBLVL2	= 1'b0;

// =============================================================================
// Debugging Options
// =============================================================================
// Set the following localparam to one to serialize operation of the CPU.
// Meant for debugging purposes.
localparam SERIALIZE = 0;

// Set the following localparam to disable invocation of the single step
// routine. Meant for debugging purposes.
localparam SSM_DEBUG = 1;

// Enables register renaming to remove false dependencies.
localparam SUPPORT_RENAMER = 1;

// Register name supplier
// 3 = SRL based circular list, smaller less performant
// 4 = FIFO based, larger, does not work correctly yet
// 			(sometimes supplies the same register twice)
// 6 = FFO / Bitmap, a find-first-ones approach with a bitmap
localparam RENAMER = 4;

// 1= enable RAT
localparam SUPPORT_RAT = 1;

// =============================================================================
// =============================================================================

// 1=out of order dispatch, maybe better performance, but huge size
// 0=in-order pipeline unit, much smaller but may stall
localparam DISPATCH_STRATEGY = 1;

// Register lookup strategy used by the reservation stations for missing data.
// Both also read the register file write port history
// 0=use out-of-order register fetch, ROB is searched for invalid args
// 1=use extra register file read ports, spec'd by the reservation stations.
localparam RL_STRATEGY = 0;

// 1=move interrupt to the start of the instruction (recommended).
// 2=defer interrupts to the start of the next instruction.
// 3=record micro-op number for instruction restart (not recommended).
localparam UOP_STRATEGY = 1;	// micro-op strategy

// 1=no interrupts allowed when micro-code machine active
localparam UCM_STRATEGY = 1;	// micro-code machine strategy

// 0= process vectors as micro-ops
//    vector instructions will be streamed into the instruction
//    stream.
// 1= process vectors in reservation stations
//    this may allow a smaller core size, but may cost performance
localparam VECTOR_STRATEGY = 0;

// Set the following to one to support backout and restore branch handling.
// backout / restore is not 100% working yet. Supporting backout / restore
// makes the core larger.
localparam SUPPORT_BACKOUT = 1'b1;

// Select building for performance or size.
// If this is set to one extra logic will be included to improve performance.
// Allows simple ALU ops to be performed on the FPU and simple FPU ops to be
// performed on an ALU. 
localparam PERFORMANCE = 1'b0;

// Predictor
// This is for the late stage predicator. The branch-target-buffer is always
// present.
//		0 = none
//		1 = backwards branch predictor (accuracy < 60%)
//		2 = g select predictor
//		3 = g share predictor
//		4 = perceptron predictor
localparam BRANCH_PREDICTOR = 0;

// The following allows the core to process flow control ops in any order
// to reduce the size of the core. Set to zero to restrict flow control ops
// to be processed in order. If processed out of order a branch may 
// speculate incorrectly leading to lower performance.
localparam SUPPORT_OOOFC = 0;

// The following indicates  to support shifted immediate values for the
// immediate mode instructions.

localparam SUPPORT_SHIFTED_IMMED = 1'b0;

// The following indicates whether to support postfix instructions or not.
// Supporting postfix instructions increases the size of the core and reduces
// the code density.
localparam SUPPORT_POSTFIX = 1;

// =============================================================================
// Instruction Modifier Support
// =============================================================================
// The following localparam enables support for predicated logic in the core.
localparam SUPPORT_PRED = 0;
localparam SUPPORT_ATOM = 0;
localparam SUPPORT_CARRY = 0;
localparam SUPPORT_REXT = 0;
localparam SUPPORT_VMASK = 0;

// The PRED_SHADOW localparam controls the maximum number of instructions
// following the predicate that are affected by it. Increasing the shadow
// increases the amount of logic generated for the core in a more than
// linear fashion. The maximum is seven instructions as that is all that
// can be encoded in the instruction. The minimum is one.
localparam PRED_SHADOW = 4;

// =============================================================================
// =============================================================================
// Allowing unaligned memory access increases the size of the core.
localparam SUPPORT_UNALIGNED_MEMORY = 1'b1;
localparam SUPPORT_BUS_TO = 1'b1;

// This localparam enables support for quad (128-bit) precision operations.
localparam SUPPORT_QUAD_PRECISION = 0;

// Supporting store forwarding may improve performance, but will also increase the
// size of the core and make it more vulnerable to security attacks.
// stores are forwarded only when there is an exact match to a store.
localparam SUPPORT_STORE_FORWARDING = 0;

// Support mutiple precisions for SAU and FPU operations. If not supported only
// 64-bit precision will be supported. Suppporting multiple precisions adds
// considerable size to the ALU / FPU. Eg. 5x larger.
localparam SUPPORT_PREC = 1'b0;

// Support for NaN tracing
localparam SUPPORT_NAN_TRACE = 0;

// Support insertion of IRQ polling instructions into the micro-op stream.
// This is relatively costly hardware wise.
localparam SUPPORT_IRQ_POLLING = 1'b0;

// The following controls the size of the reordering buffer.
// Setting ROB_ENTRIES below 12 may not work. Setting the number of entries over
// 63 may require changing the sequence number type. For ideal construction 
// should be a multiple of the machine width (4).
localparam ROB_ENTRIES = 16;

// Number of entries supporting block operate instructions.
localparam BEB_ENTRIES = 4;

// The following is the number of ROB entries that are examined by the 
// scheduler when determining what to issue. The schedule window is
// between the head of the queue and WINDOW_SIZE entries backwards.
// Decreasing the window size may reduce hardware but will cost performance.
localparam SCHED_WINDOW_SIZE = 8;

// The following is the number of branch checkpoints to support. 16 is the
// recommended maximum. Fewer checkpoints may reduce core performance as stalls
// will result if there are insufficient checkpoints for the number of
// outstanding branches. More checkpoints will only consume resources without
// improving performance significantly.
localparam NCHECK = 8;

localparam LOADQ_ENTRIES = 8;
localparam STOREQ_ENTRIES = 8;

localparam pL1CacheLines = `L1CacheLines;
localparam pL1LineSize = `L1CacheLineSize;
localparam pL1ICacheLines = `L1CacheLines;
// The following arrived at as 512+32 bits for word at end of cache line, plus
// 40 bits for a possible constant postfix
localparam pL1ICacheLineSize = `L1ICacheLineSize;
localparam pL1Imsb = $clog2(`L1ICacheLines-1)-1+6;
localparam pL1ICacheWays = `L1ICacheWays;
localparam pL1DCacheWays = `L1DCacheWays;

localparam INSN_LEN = 8'd6;

const cpu_types_pkg::pc_address_t RSTPC	= 64'h00000100;
const cpu_types_pkg::address_t RSTSP = 32'h00009000;
const cpu_types_pkg::pc_address_t SYSCALL_VECT = 64'h00000C00;


// =============================================================================
// Instruction Support
// =============================================================================

// This localparam adds support for capabilities instructions. Increases the
// size of the core. An FPU must also be enabled.
localparam SUPPORT_CAPABILITIES = 1'b0;

localparam SUPPORT_SIMD = 0;
// Support for vector operations.
localparam SUPPORT_VECTOR = 0;
localparam SUPPORT_GRAPHICS = 0;
localparam SUPPORT_FDP = 0;
localparam SUPPORT_FLOAT = 0;
localparam SUPPORT_TRIG = 0;
localparam SUPPORT_CSR = 1;
localparam SUPPORT_CSR0 = 0;
localparam SUPPORT_CSR1 = 1;
localparam SUPPORT_BRANCH0 = 0;
localparam SUPPORT_BRANCH1 = 1;
localparam SUPPORT_CRYPTO0 = 0;
localparam SUPPORT_CRYPTO1 = 0;
localparam SUPPORT_COUNT0 = 0;
localparam SUPPORT_COUNT1 = 1;
localparam SUPPORT_SHIFT0 = 0;
localparam SUPPORT_SHIFT1 = 1;
localparam SUPPORT_INFO0 = 0;
localparam SUPPORT_INFO1 = 1;
localparam SUPPORT_IMUL2 = 1;
localparam SUPPORT_IMUL3 = 0;
localparam SUPPORT_FMA2 = 1;
localparam SUPPORT_FMA3 = 0;
localparam SUPPORT_FRCPA2 = 1;
localparam SUPPORT_FRCPA3 = 0;
localparam SUPPORT_NNA2 = 0;
localparam SUPPORT_NNA3 = 0;
localparam SUPPORT_FMA4 = 0;
localparam SUPPORT_FMA5 = 0;
localparam SUPPORT_IDIV4 = 1;
localparam SUPPORT_IDIV5 = 1;
localparam SUPPORT_ISQRT4 = 0;
localparam SUPPORT_ISQRT5 = 0;
localparam SUPPORT_TRIG4 = 0;
localparam SUPPORT_TRIG5 = 0;
localparam SUPPORT_MEM4 = 1;
localparam SUPPORT_MEM5 = 0;
localparam SUPPORT_BFLD0 = 0;
localparam SUPPORT_BFLD1 = 0;

localparam SUPPORT_PFX3 = 0;
localparam SUPPORT_CANARY = 0;

// =============================================================================
// Resources
// =============================================================================

// Number of architectural registers including registers to support vector
// operations. Each vector register needs four registers.
//localparam NREGS = 40*THREADS+(SUPPORT_VECTOR ? 128 : 0);
//localparam AREGS = 40*THREADS+(SUPPORT_VECTOR ? 128 : 0);
localparam NREGS = SUPPORT_VECTOR ? 328 : SUPPORT_FLOAT ? 72 : 40;
localparam AREGS = SUPPORT_VECTOR ? 328 : SUPPORT_FLOAT ? 72 : 40;
localparam REGFILE_LATENCY = 2;


// Number of physical registers supporting the architectural ones and used in
// register renaming. There must be significantly more physical registers than
// architectural ones, or performance will suffer due to stalls.
// Must be a multiple of four. If it is not 512 or 256 then the renamer logic will
// need to be modified.
// To the register file PREGS=<256 will use the same number of BRAMs as PREGS=256
// therefore may as well allow 256 PREGS.
localparam PREGS = AREGS * 4;

// Number of register read ports. More ports allows more simultaneous reads
// (obvious) and may increase performance. However, most instructions will
// have two or fewer arguments, and allowing for four instructions at once
// means an average of eight ports per cycle.
// Currently should be 16.
localparam NREG_RPORTS = 16;

// Number of register write ports. Mort ports allows more simultabeous writes
// and may increase performance. The default is set to the machine width.
// Note: not all instruction write the register file so it may be possible
// to use fewer write ports without losing too much performance.
localparam NREG_WPORTS = 4;//MWIDTH;
localparam NREG_FP_WPORTS = 1;//MWIDTH;
localparam NREG_EXT_WPORTS = 1;//MWIDTH;

// Number of data ports should be 1 or 2. 2 ports will allow two simulataneous
// reads, but still only a single write.
localparam NDATA_PORTS = 1;
// The following is now defunct, AGEN is in the FPU.
// Number of AGENs should be 1 or 2. There is little value in having more agens
// than there are data ports.
localparam NAGEN = 1;

localparam LSQ_ENTRIES = 8;
localparam LSQ2 = NDATA_PORTS > 1;		// Queue two LSQ entries at once?

// Increasing the number of SAUs will increase performance. There must be at
// least one SAU.
// Note that adding an FPU may also increase integer performance if PERFORMANCE
// is set to 1.
localparam NSAU = 2;			// 1 or 2
localparam NFPU = 1;			// 1 or 2
localparam NFMA = 0;			// 0, 1 or 2
localparam NDFPU = 0;		// 0 or 1
localparam NLSQ_PORTS = 1;
localparam NFRQ = 6;

localparam SUPPORT_XPIPE0 = 1'b0;
localparam SUPPORT_XPIPE1 = 1'b1;
localparam SUPPORT_XPIPE2 = 1'b1;
localparam SUPPORT_XPIPE3 = 1'b0;
localparam SUPPORT_XPIPE4 = 1'b1;
localparam SUPPORT_XPIPE5 = 1'b0;
localparam SUPPORT_XPIPE6 = 1'b0;

localparam RAS_DEPTH	= 4;

localparam SUPPORT_RSB = 0;

// Depth of internal stack for exceptionb processing.
localparam ISTACK_DEPTH = 16;

// Default number of reservation station entries in a reservation station.
localparam NRSE = 2;
// Numbers of RSE's for specific pipes
localparam NRSE_XPIPE0 = 1;
localparam NRSE_XPIPE1 = 2;
localparam NRSE_XPIPE2 = 2;
localparam NRSE_XPIPE3 = 1;
localparam NRSE_XPIPE4 = 2;
localparam NRSE_XPIPE5 = 1;
localparam NRSE_XPIPE6 = 1;

localparam MICROOPS_PER_INSTR = SUPPORT_VECTOR | SUPPORT_FLOAT ? 16 : 4;

localparam SUPPORTED_PRECISIONS = "___O_";
