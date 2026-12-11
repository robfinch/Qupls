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
Most recently parallel SIMD instructions have been removed from the ISA.
They were redundant as vector operations with a length of one register perform almost identically, except
for two bits in the instruction.
The vector length and precision (element size) are both now encoded in a prefix instruction.
If the prefix is not present, then the vector length is assumed to be 512 bits.
Older additions are multiple threads of execution, and multiple streams (branch paths) of execution.
Provision for capabilities instructions were added to the instruction set.
The capabilities version of the core requires 256-bit registers as a 64-bit capability is part of the register.
This increases the size of the core considerably and turns Qupls into a 256-bit machine.

### Features Superscalar Out-of-Order version (Qupls5.sv)
* Fixed 32-bit parcel length instruction set. (prefixes/postfixes may make it considered to be variable length).
* 64-bit datapath / support for 128-bit floats (128-bit datapath for capabilities)
* 16 entry (or more) reorder entry buffer (ROB)
* 32 integer register, 32 floating-point registers, and 32 vector registers
* Constants may be substituted for registers, using constant postfix instructions.
* Register renaming to remove dependencies.
* Dual operation instructions (with prefix): Rt = Ra op Rb op Rc
* Standard suite of ALU operations, add, subtract, compare, multiply and divide.
* Arithmetic right shift with round.
* Bitfield operations.
* Conditional relative branch instructions with 8-bit displacements
* Load / store 1 to 8 bytes. Indexed and IP relative addressing available.
* Vector operations.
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
r0 may be used as a GPR.
The vector register file has it own set of registers.
Masked value branches were added.
The most recent major change was to the register organization.
->not true anymore. There are now 128 GPRs instead of 32 and no explicit vector registers.
r0 is once again the value zero.
#### Previous changes
The most recent major change to the ISA was a switch back to fixed length instructions.
r0 is now a completely general-purpose register. (r63 is specified to get a zero value for memory base / index registers).
There should not be a signficant effect on the performance caused by reducing the number of registers.
Micro-code has been removed.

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
The register file is 12r6w (12 read ports and 6 write ports).
Register file read ports are dynamically connected; up to 48 read port requests are fed into a 4:1 mux.
(The number of read and write ports on the register file is configurable).
There is now demultiplexing of read ports for reading.
The physical register file is split into four logical files: integers, floats, vectors, and special.

#### Integer Registers
There are 32 integer registers.
None of the registers have dedicated purposes or meanings.
But r0 reads as zero when used as a base register in memory operations.
There are some suggestions on which registers should be used for linkage and stack pointer.

#### FLoating-Point Registers
There are 32 floating-point registers.
None of the registers have dedicated purposes or meanings.

#### Vector Registers - 32
There are 32 vector registers. 

#### Logical Registers
| Log.| Phys. | Bits |                               |
|-----|-------|------|-------------------------------|
|  32 |  128  |  64  | integer registers,            |
|  32 |  128  |  64  | floating-point registers      |
|  32 | 1024  | 512  | vector registers              |
|   8 |   32  |  64  | specially dedicated registers |
|-----|-------|------|-------------------------------|
|     | 1312  |      | total                         |


#### Physical Register File
The physical register file is configurable.
If configured with less than 1024 registers then the vector registers are not supported.
For the default configuration the physical register file contains 512x64-bit registers.
Architectural registers are renamed using the physical registers to remove dependencies.
There are 72 architectural registers, giving 4.0 physical registers for each architectural one.

### Instruction Length
The author has found that in an FPGA the decode of variable length instruction length was on the critical timing path, limiting the maximum clock frequency and performance.
The author has done a little more work on this and it seems possible to do fast enough.
But an issue is predicting the next IP value.
Hence the move back to a fixed instruction length. However, the instruction set may be viewed as variable length once postfixes are considered.

### Instruction alignment
Instructions are aligned on tetra (32-bit) boundaries. Conditional branch displacements are in terms of tetras.
Conditional branches have effectively a 10 bit range. However this can be extended to 33 bits with a postfix.
For software compatibility a critical 18 bits range was needed.
Subroutines may be aligned on any tetra boundary, allowing position independent code placement.
Unconditional branch and jump displacements are in terms of tetras to accomodate the location of subroutines.

### Position Independant Code
Code is relocatable at any tetra boundary; however, within a subroutine or function the instructions should be contiguous, a multiple of four bytes.

### Pipeline
Yikes!
There are roughly nine stages in the pipeline, fetch, extract (parse), translate, decode, rename, dispatch, issue, execute and writeback.
The first few stages (up to rename) are in-order stages.
#### Fetch / Extract Stages
The first step for an instruction is instruction fetch.
At instruction fetch two instruction cache lines are fetched to accomodate instructions spanning cache lines.
That means up to 32 instructions are fetched, but only four are processed further.
Instructions that were fetched from the cache are buffered, this helps to allow alternate patch fetching.
Four instructions are extracted from the cache lines. The fetched instructions are right aligned as a block according to the instruction pointer value.
A portion of the cache line following the instruction is also associated with the instruction so that constants may be decoded.
If there is a hardware interrupt, it is flagged on the instruction where the interrupt occurred.
Instruction prefixes are fused into the next instruction.
#### Translate Stage
At this stage ISA instructions are translated into groups of micro-ops. There is currently a configurable maximum of 16 micro-ops for any instruction.
Most instructions are a direct 1:1 translation but some instructions require more micro-ops.
Vector instructions are expanded from 1 ISA instruction into multiple micro-ops depending on vector length.
16 micro-ops should be enough to allow some FP iterative operations like NR-divide.
#### Decode Stage
After instruction fetch, extract and translate the instructions are decoded. Not all decoding is done here.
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
Vector instructions issue multiple times. They are held in a reservation station until complete.
#### Execute Stage
The next stage is execution. Note that the execute stage waits until all the instruction arguments are valid before trying to execute the instruction.
(This is checked by the scheduler). The predicate register must be valid.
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
Six results per clock cycle are selected from the execution pipes to update the register file.
Writeback reorders instructions into program order reading the oldest instructions from the ROB.
The core may writeback or commit six instructions per clock cycle.
Exceptions and several other oddball instructions like CSR updates are also processed at the commit stage.
The commit stage will only commit instructions within the same checkpoint in any given clock cycle as the RAT is restricted to processing within only a single checkpoint at a time.
Up to six instructions may be committed in a clock cycle. Four instructions of any type followed by up to two invalid instructions. 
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
Most instructions apply for either scalar or vector operations.
Vector or scalar registers are selected depending on the opcode.

### Formats
Some basic instruction formats should give an idea.
![Instruction Formats](./doc/Qupls5ifmts.jpg)
### Dual Operation Instructions
Many register-register operate instructions support dual operations on the registers via a prefix instruction.
They are of the form: Rt = (Ra op Rb) op Rc.
For instance, the AND_OR instruction performs an AND operation followed by an OR operation.
The compiler treats the processor as if it has only two source operands.
In many cases, the third operand is used as a mask register for vector operations.
Later in the optimization phase instructions that can be turned into dual-operations are dectected.

### Arithmetic Operations
The ISA supports many arithmetic operations including add, sub, mulitply and divide.
Multi-bit shifts and rotates are supported.
And a full set of logic operations and their complements are supported.
Many ALU operations support three source registers and one destination register.
Floating-point compares may be performed in an ALU.

### Floating-point Operations
The ISA supports floating-point add, subtract, multiply and divide instructions.
Several floating-point ops have been added to the core, including fused multiply-add, reciprocal and reciprocal square root estimates and sine and cosine functions.
Four precisions are directly supported: half, single, double, and quad.
Quad precision operations are supported using even/odd register pairs. (Quad precision is a WIP).
The even/odd pair is stored in the reservation station as a pair.
The FPU can also perform many of the simpler ALU operations, this increases the number of instructions that can be handled in parallel.

### Large Constants
Large constants are supported by embedding them in the instruction stream using constant postfixes following the instruction.
The constant postfix specifies which register is overridden.
There is currently a maximum of six postfixes allowed which is enough for two 64-bit constants.
Any of the three source registers may be turned into a constant.

### Branches
Conditional branches are a fused compare-and-branch instruction. Values of two registers are compared, then a branch is made depending on the relationship between the two.
Branches may work with different precisions.
The branch displacement is only 10 bits. Extending the displacement is possible. Branch-to-register is also supported.
Having an at least 18-bit displacement was deemed critical for software compatibility.
Some branches may increment or decrement the first source register. (iblt ibltu ible ibleu dbne dbnez).
A masked value form of branches is supported where the values to be compared are first masked against the contents of another register.
Masked value branches allow selection of the bits significant to the branch operation.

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
There are a handful of vector instructions that are not implemented due to the implementation.
For instance, a vector slide instruction may slide the operand a maximum of 64-bits.
How many elements are slid depends on the element size.
The CPU has logic to trap on unimplemented instructions.

### Example Code
```
start:
# set global pointers
	loadi %sp,$0xFFFFFFFFFFFEFFF0
	loada %gp,_start_bss
	loadi %t0,exit_adr
	move %lr1,%t0
	loadi %t0,$20
	add %t1,%t1,$1
	add %t3,%t3,$1
	add %t3,%t3,$1
	add %t3,%t3,$1
	add %t3,%t3,$1
	add %t1,%t1,$1
	subtract %sp,%sp,$8
	store %t0,[%sp]
	bsr _ClearScreen
	bsr _Fibonacci
	bsr _Delay3s
	bsr _Delay3s
	bsr _ClearScreen
	subtract %sp,%sp,$8
	loadi %t3,$0
	loadi %t0,$13
	loadi %t1,$2
.testloop:
	store %t1,$0xFFFFFFFFFEDFFF00
	add %t3,%t3,$1
	add %t3,%t3,$1
	add %t3,%t3,$1
	add %t3,%t3,$1
	add %t1,%t1,$1
	blt %t1,%t0,.testloop
.rept 32
	nop
.endr
	store %t0,[%sp]
	bra _Fibonacci
#	bra _bootrom
exit_adr:
.rept 32
	nop
.endr
```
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
Qupls5 will use vasm and vlink to assemble and link programs. vlink is used 'out of the box'.
A Qupls5 backend is being written for vasm.
The Arpl compiler may be used for high-level work and compiles to vasm compatible source code.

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
Under absolutely ideal conditions the core may execute four instructions or eight operations per clock.
All stages support processing at least four instructions per clock.
Realistically the core will typically execute less than one instruction per clock.

# Putting the Core Together
There are many components to the CPU core.
Some components are generic library components found elsewhere in Github repositories.
All components germaine to Qupls begin with name prefix "Qupls" and are in the Qupls repository.

Qupls5.sv is the top level for the CPU. Minimum of about 200k LUTs.
Qupls5_mpu.sv is the top level for the MPU which contains the CPU, timers, and interrupt controller.

# Issues
* Dual-operation instructions are not used very often. They consume LUT resources and likely extra power.
* There are a lot of physical registers, perhaps too many. There may be a better way to implement the vector registers.
* Core does not work yet, a long ways to go.
