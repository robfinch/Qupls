# Welcome to Qupls5 (Q+)

## Overview
Qupls is an implementation of the Qupls instruction set architecture. The ISA is for a 64-bit general purpose machine.
The Qupls ISA supports vector operations.
A work in progress is support for the PowerISA instruction set.

### Versions
Qupls5 is the most recently worked on version. Qupls5 is the 2026 version of the Thor processor which has evolved over the years.
Different versions are completely incompatible with one another as the author has learned and gained more experience.

### History
Qupls5 is the most recently worked on version beginning in November 2026.
Work started on Qupls4 in November of 2025;
Work started on Qupls2 in February of 2025; then Qupls3 started in March.
Work started on Qupls in November of 2023. Many years of work have gone into prior CPUs.

### Upcoming Changes
Support for the PowerISA instruction set is in the works.
The register file will likely be split into separate files for integer and float operations.
It is desired to support 128-bit float arithmetic better.
The author is working out the best way to achieve this.

### Recent Additions / Changes
Instructions are now 32-bit PowerISA instructions!
Older additions are multiple threads of execution, and multiple streams (branch paths) of execution.
The number of register file write ports was reduced to four from six.

### Features Superscalar Out-of-Order version (Qupls5.sv)
* Fixed 32-bit parcel length instruction set. (prefixes/postfixes may make it considered to be variable length).
* 64-bit datapath
* 16 entry (or more) reorder entry buffer (ROB)
* 32 integer register, 32 floating-point registers
* Register renaming to remove dependencies.
* Standard suite of PowerISA ALU operations, add, subtract, compare, multiply and divide.
* Conditional relative branch instructions with 18-bit displacements
* Load / store 1,2,4 or 8 bytes. Indexed and IP relative (with prefix) addressing available.
* 4-way Out-of-order execution of instructions
* 1024 entry, three way TLB for virtual memory support, shared between instruction and data
* Message signaled interrupt handling.
* Multiple threads/streams of execution.

## Out-of-Order Version
### Status
Qupls5 is primarily begin designed with some code inherited from Qupls4 and other projects.
The Qupls4 OoO machine is currently in development. A long way to go yet. Some synthesis runs have been performed to get a general idea of the size and timing.
The goal is 100 MHz operation.
### Historic Changes
Qupls5 used to use the Qupls5 ISA which has now been switched to PowerISA.
#### Previous changes

### Threads / Streams
In the works is support for multiple threads and streams of execution.
The core may support multiple threads of execution.
* Each thread has its own set of registers.
Increasing the number of threads beyond a small number will need to increase the physical register file size, potentially causing performance loss.
* Number of threads supported is a core parameter.
* Alternate path fetching (APF) for branches may be supported.
* Currently the core chooses threads to run based on a thread weight (or probability) register. 
* A randomly generated value must be less than the weight for the thread to be selected to run.
* Any stream may be choosen to run at 1/8 probability estabished by the weights register to allow alternate paths to progress.
This is overridden by the thread selection above.

### Register File
The register file is 16r4w (16 read ports and 4 write ports).
Register file read ports are dynamically connected; up to 32 read port requests are fed into a 2:1 mux.
(The number of read and write ports on the register file is configurable).
There is now demultiplexing of read ports for reading.
The physical register file is split into four logical files: integers, floats, vectors, and special.

#### Integer Registers
There are 32 integer (fixed point) registers.

#### FLoating-Point Registers
There are 32 floating-point registers.

#### Logical Registers
| Log.| Phys. | Bits |                               |
|-----|-------|------|-------------------------------|
|  32 |  128  |  64  | integer registers,            |
|   8 |   32  |  64  | specially dedicated registers |
|  32 |  128  |  64  | floating-point registers      |
|-----|-------|------|-------------------------------|
|     |  288  |      | total                         |


#### Physical Register File
The physical register file is configurable.
The size of the register file is now calculated as four times the number of logical registers.
Architectural registers are renamed using the physical registers to remove dependencies.
There are 72 architectural registers, giving 4.0 physical registers for each architectural one.

### Please see the PowerISA documentation for desriptions of instructions.

### Instruction Length
Since this core implements the PowerISA instructions are fixed at 32-bits in size.
However, the instruction set may be viewed as variable length once postfixes are considered.

### Instruction alignment
Instructions are aligned on tetra (32-bit) boundaries. Conditional branch displacements are in terms of tetras.
Conditional branches have effectively a 18 bit range. However this can be extended to 33 bits with a postfix.
For software compatibility a critical 18 bits range was needed.
Subroutines may be aligned on any tetra boundary, allowing position independent code placement.
Unconditional branch and jump displacements are in terms of tetras to accomodate the location of subroutines.

### Position Independant Code
Code is relocatable at any tetra boundary; however, within a subroutine or function the instructions should be contiguous, a multiple of four bytes.

### Pipeline
![Qupls5 Block Diagram](./doc/Qupls5BlockDiagram.jpg)
Yikes!
There are roughly ten stages in the pipeline, fetch, extract (parse), translate, fifo, decode, rename, dispatch, issue, execute and writeback.
The first few stages (up to rename) are in-order stages.
#### Fetch / Extract Stages
The first step for an instruction is instruction fetch.
At instruction fetch two instruction cache lines are fetched to accomodate instruction bundles spanning cache lines.
That means up to 32 instructions are fetched, but only four are processed further.
Four instructions are extracted from the cache lines. The fetched instructions are right aligned as a block according to the instruction pointer value.
If there is a hardware interrupt, it is flagged on the instruction where the interrupt occurred.
Instruction prefixes are fused into the next instruction.
#### Translate Stage
This stage is a simple decoding stage called translate to distinguish it from decode.
At this stage ISA instructions are translated (decoded) into groups of micro-ops.
There is currently a configurable maximum of four micro-ops for any instruction.
Most instructions are a direct 1:1 translation but some instructions require more micro-ops.
#### FIFO
In this stage the 16 potential micro-ops resulting from translate are stored in a FIFO so that later pipeline stages may have access.
The FIFO accepts 16 micro-op inputs and outputs four micro-ops per clock cycle.
#### Decode Stage
After instruction fetch, extract, translate and FIFO the instructions are decoded. Not all decoding is done here.
Some decoding is left to the execute stage. It is more compact to pass an encoded value to execute than a wide decode bus.
Execute locally decodes some signals.
The decode stage also decodes constants and constant postfxes following the instruction.
#### Rename Stage
Target logical registers are assigned names from a name supplier component which can supply up to four names per clock cycle.
Target name mappings are stored in the RAT.
Decoded architectural registers are renamed to physical registers.
The instruction (micro-op) decodes are placed in the reorder buffer / queued.
#### Dispatch
Instructions are dispatched to reservation stations by this stage.
Not every combination of four instructions is supported within a single clock cycle.
The dispatcher may dispatch up to six micro-op instructions per clock cycle.
Disatch is currently out-of-order. Out-of-order dispatch does not stall the pipeline.
#### Issue Stage
Once instructions are queued in the ROB they may be scheduled for execution.
The instruction scheduler is now distributed amongst the reservation stations which become active when instructions with valid arguments are ready.
#### Execute Stage
The next stage is execution. Note that the execute stage waits until all the instruction arguments are valid before trying to execute the instruction.
(This is checked by the scheduler).
Instruction arguments are made valid by the execution or writeback of prior instructions.
Note that while the instruction may not be able to execute, issue and execute are *not* stalled.
Other instructions are issued and executed while waiting for an instruction missing arguments.
This is the out-of-order feature of the processor.
Execution of instructions can be multi-cycle as for loads, stores, multiplies and divides.
Many instructions may be in the process of being executed at the same time, for example 6.
There are six execution pipelines. They are organized as three pairs of pipelines. Each pipeline in a pair is identical (depending on config).
The pipelines are organized according to instruction latency. The first pair supports instruction of single cycle latency.
The second pair supports instruction requiring up to five cycles of latency. The last pair of pipelines supports variable latency instructions.
Note that many simpler instructions can execute on any pipeline.
#### Writeback / Commit Stage
At the end of instruction execution the result is placed into the register file.
There may be a lot of instructions being executed at the same time depending on the availability of functional units.
The results of instructions executed are fed to queues. Many queues may all be loaded during the same clock cycle.
Four results per clock cycle are selected from the execution pipes to update the register file.
Writeback reorders instructions into program order reading the oldest instructions from the ROB.
The core may writeback or commit six instructions per clock cycle.
Exceptions and several other oddball instructions like SPR updates are also processed at the commit stage.
Up to four instructions may be committed in a clock cycle. Four instructions of any type. 
Note that interrupts are processed at the first micro-op of an instruction which may contain multiple micro-ops.
This ensures the previous instruction is complete before the interrupt is processed.
### Branch Prediction
There are two branch predictors, A BTB, branch-target-buffer predictor used early in the pipelineto select the next IP,
and a gselect predictor used later.
The BTB has 1024 entries. The gselect predictor is a (2,2) correlating predictor with a 512 entry history table.
Even if the branch is correctly predicted a number of instructions may end up being stomped on the ROB.
Currently the gselect branch prediction is disabled while work is being done on other aspects of the core.

### Interrupts and Exceptions
Interrupts and exceptions are precise.
There is a separate exception vector table for each operating mode of the CPU.
The exception vector table address is built in to the CPU and accessible as CSRs.
There are sixty-three interrupt levels supported.
Interrupts are message signaled (QMSI).
A message is sent by a device to an interrupt controller which then feeds the CPU core.
The QMSI controller snoops the response bus for interrupt messages, which are signaled as an error condition.

## Instruction Set

### Overview
The instruction set being implemented is the PowerISA instruction set.
There is significant documenation of this instruction set available on the web.

### Currently Supported Instructions                      
Instruction support is ongoing.

| Arith   |        | Logic  | Branch | Memory |       | Misc.  |
|---------|--------|--------|--------|--------|-------|--------|
| ADDI    | MULLI  | ANDI   | B      | LBZ    | STB   | MTSPR  |
| ADDIC   | MULW   | ANDIS  | BC     | LHZ    | STH   | MFSPR  |
| ADDIS   | MULHW  | ORI    | BCLR   | LHA    | STW   | PREFIX |
| ADD     | MULHWU | ORIS   | BCCTR  | LWZ    | STBU  | MCRF   |
| ADDO    | DIVW   | XORI   | BCTAR  | LBZU   | STHU  |        |
| ADDE    | DIVWU  | XORIS  |        | LHZU   | STWU  |        |
| ADDEO   |        | AND    | CMPI   | LWZU   | STBX  |        |
| ADDME   | RLWINM | ANDC   | CMPLI  | LBZX   | STHX  |        |
| ADDZE   | RLWNM  | OR     | CMP    | LHZX   | STWX  |        |
| SUBFI   | RLWIMI | NAND   | CMPL   | LHAX   | STBUX |        |
| SUBFIC  | RLDIC  | NOR    |        | LWX    | STHUX |        |
| SUBF    | SLW    | XOR    | CRAND  | LBZUX  | STWUX |        |
| SUBFE   | SRW    | EQV    | CRNAND | LHZUX  |       |        |
| SUBFEO  | SRAW   | ORC    | CRANDC | LWZUX  |       |        |
| SUBFME  | SRAWI  |        | CROR   | LD     |       |        |
| SUBFMEO |        |        | CRNOR  | LDU    |       |        |
| SUBFZE  |        |        | CRORC  | LDX    |       |        |
|         |        |        | CRXOR  | LDUX   |       |        |
|         |        |        | CREQV  |        |       |        |

### Currently Supported Special Registers
| SPR |
|-----|
| CR  |
| XER |
| LR  |
| CTR |
| TAR |
| PVR |
| PIR |

### Arithmetic Operations
The ISA supports many arithmetic operations including add, sub, mulitply and divide.
Multi-bit shifts and rotates are supported.
And a full set of logic operations and their complements are supported.
Floating-point compares may be performed in an ALU.

### Floating-point Operations
The ISA supports floating-point add, subtract, multiply and divide instructions.
Several floating-point ops have been added to the core, including fused multiply-add, reciprocal and reciprocal square root estimates and sine and cosine functions.

### Large Constants
Large constants up to 34 bits are supported by embedding them in the instruction stream using constant prefixes with following the instruction.

### Branches
Conditional branches test a condition register then branch.
Conditional branch to the link, count, or target address register are possible.
Having an at least 18-bit displacement was deemed critical for software compatibility.
Some branches may decrement the counter as part of the branch operation.

### Loads and Stores
Load and store operations are queued in a memory (load/store) queue.
Once the operation is queued execution of other instructions continues.
The core currently allows only strict ordering of memory operations.
Load and store instructions are queued in program order.
Stores are allowed to proceed only if it is known that there are no prior instructions that can cause a change of program flow.
Stores may forward results to loads in some circumstances (the load and store must match exactly).
Store forwarding is a configuration option which is off by default as it increases the size of the load/store unit considerably.
There are bits in control register zero assigned for future use to indicate more relaxed memory models.

### Unimplemented Instructions
There are a numerous instructions that are not implemented. There are a lot of PowerISA instructions.
The goal is to support a base level of the ISA.

## Memory Management
The core uses virtual addresses which are translated by a TLB.
The MMU is internal to the core.
The default MMU page size is 8kB.
The page size may be set by MMU registers between 64B and 2MB.
It was based on the recommendation that the page size be at least 16kB to improve memory efficiency and performance.
The large page size also means that the address space of the test system can be mapped using only a single level of tables.
Many small apps <8MB can be managed using just a single MMU page.
The lowest page level may be shortcutted allowing 8MB pages instead of 8kB.

### TLB
The TLB is two-level. The first level is eight entries that are fully associative and can translate an address within a clock cycle.
The second level is three-way associative with 1024 entries per way.
Instructions and data both use the same TLB and it is always enabled.
The TLB is automatically loaded with translations allowing access to the system ROM at reset.
One of the first tasks of the BIOS is to setup access to I/O devices so that something as simple as a LED display may happen.
TLB updates due to a TLB miss are deferred until the instruction commits to mitigate Spectre attacks.
If the TLB miss processor runs into an invalid page table entry then a page table fault occurs.

### Table Walker
There is a hardware page table walker.
The table walker is triggered by a TLB miss and walks the page tables to find a translation.

### Instruction Cache
The instruction cache is a four-way set associative cache, 32kB in size with a 512-bit line size.
There is only a single level of cache. (The system also caches values from DRAM and acts a bit like an L2 cache).
The cache is divided into even and odd lines which are both fetched when the PC changes.
Using even / odd lines allows instructions to span cache lines.

### Data Cache
The data cache is 64kB in size. The ISA and core implementation supports unaligned data accesses.
Unaligned access support is a configurable option as it increases the core size.
Accesses spanning a memory page boundary (8kb) take longer to process.

# Software
This is where the advantage of using an existing ISA appears. Existing toolsets may be used.
The author uses the vbcc compiler for the Power instruction set.
Qupls5 will use vasm and vlink to assemble and link programs. vlink is used 'out of the box'.
A Qupls5 backend is being written for vasm.

# Core Size
The unoptimized minimum core size (done by selecting run-time-optimized with no heirarchy flatten) is around 400k LUTS (640k LC's).
It looks like an area optimized core will be under 200k LUTs (minimal core is about 230k LUTs).
The minimum core size includes only basic integer instructions, and only three pipelines.
The minimum size does not allow for much parallelism.
Better performance may be had using a pipelined in-order processor which is much smaller.
The core size seems to be constantly increasing as updates occur.

# Performance
The new goal is 100+ MHz operation; components are being updated to reach the new target.
The toolset indicates the core should be able to reach 100 MHz operation (in a -2 device).
Under absolutely ideal conditions the core may execute four instructions per clock.
All stages support processing at least four instructions per clock.
Realistically the core will typically execute less than one instruction per clock.

# Putting the Core Together
There are many components to the CPU core.
Some components are generic library components found elsewhere in Github repositories.
All components germaine to Qupls begin with name prefix "Qupls" and are in the Qupls repository.

Qupls5.sv is the top level for the CPU. Minimum of about 200k LUTs.
Qupls5_mpu.sv is the top level for the MPU which contains the CPU, timers, and interrupt controller.

# Issues
* Core does not work yet, a long ways to go.
