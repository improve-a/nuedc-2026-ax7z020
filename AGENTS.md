# NUEDC Zynq Project Instructions

## 1. Project purpose

This workspace is used to prepare for the National Undergraduate Electronics Design Contest (NUEDC) with an ALINX Zynq-7000 development platform.

The user's main responsibility is **digital signal processing and FPGA implementation**, including:

- ADC/DAC digital interfaces
- Verilog/SystemVerilog and Vivado
- FIR, simple IIR, CIC, DDS/NCO, DDC/DUC and FFT
- peak/energy estimation and threshold decisions
- AXI-Stream, FIFO, clock-domain crossing, AXI DMA and PS-PL interaction
- hardware bring-up, ILA debugging and test automation

Prefer solutions that can be built, simulated, synthesized and tested during a contest. Avoid unnecessary architectural complexity.

## 2. Confirmed hardware context

- The actual Zynq device is confirmed as **XC7Z020 in CLG400 package**.
- Do not treat the board as XC7Z035.
- The exact speed grade must be taken from the full chip marking or the active Vivado project; do not guess it.
- Use the **AX7Z020** manual, schematics and matching example projects as the board-level source of truth.
- Ignore unrelated board variants unless the user explicitly asks to compare them.
- The contest signal generator is specified up to 20 MHz. The Zynq PL is the processing platform; high-speed analog acquisition/output normally requires external ADC/DAC modules rather than the on-chip XADC.
- Candidate/reference modules in the vendor materials include AN9238/AD9238-class ADC examples and AN9767/AD9767-class DAC examples. Treat the exact purchased module and schematic as the source of truth.

## 3. Source-of-truth priority

When sources disagree, use this order:

1. Current Vivado project files, source code, XDC and generated reports
2. Physical chip markings, board photos and measured electrical behavior
3. AX7Z020 schematics and `AX7Z020开发板用户手册.pdf`
4. Matching vendor example projects under `course_s1`, `course_s2_sdk`, `hardware` and `配套模块`
5. Vendor tutorials and chip datasheets
6. General internet knowledge

Always identify the evidence used. For hardware claims, include the document name and PDF page number whenever possible.

## 4. Repository navigation

The root `readme_学习从我开始.txt` describes the vendor package structure. Use it as the first directory map.

Important areas:

- `01_hardware/` and `hardware/`: schematics, PCB files, structure drawings and chip/module datasheets
- `course_s1/`: Zynq/Vivado basics, board detection, PL/PS, constraints, ILA, AXI and basic examples
- `course_s2_sdk/`: bare-metal SDK/Vitis examples, ADC, DAC, DMA, DDR, HDMI, Ethernet and PS-PL interaction
- `course_s3_hls/`: HLS/video material; low priority unless explicitly requested
- `course_s4_linux/`: Linux/Qt/OpenCV/driver material; low priority unless Linux is selected
- `配套模块/`: expansion-module documentation and example designs
- `lwip_2017_4/` and LWIP update PDF: use only for Ethernet/LWIP work

## 5. PDF and documentation workflow

Do not repeatedly attempt to read entire large PDFs in one prompt.

For each important PDF:

1. Extract searchable text into `docs/extracted/` while keeping page boundaries.
2. Create a concise index under `docs/indexes/` containing chapter, function, board/module, relevant page range and example-project path.
3. Preserve the original PDF as the authoritative visual source.
4. If a page contains a schematic, pin table, block diagram or screenshot, inspect/render that page rather than trusting text extraction alone.
5. Cite claims as `PDF filename, PDF page N`.

Focus indexes and summaries on AX7Z020 and the modules relevant to the current contest work. Do not introduce unrelated board variants into project notes unless explicitly requested.

## 6. Engineering workflow

For every implementation task:

1. Inspect relevant documents, source files, IP configuration and XDC before editing.
2. State assumptions and unresolved hardware facts.
3. Propose a small, testable plan.
4. Prefer modifying a copied working project; never overwrite the only vendor reference project.
5. Keep changes minimal and reviewable.
6. Add simulation or a deterministic self-test where practical.
7. Check clock domains, reset polarity, data width, signedness, latency and valid/ready alignment.
8. Run available lint, simulation, synthesis or implementation checks.
9. Summarize changed files, verification performed, remaining risks and exact next hardware test.

## 7. FPGA-specific rules

- Never invent XDC pin assignments. Trace them to the correct schematic/manual/example.
- Do not change I/O standards or bank voltages without checking the schematic and bank supply.
- Treat all asynchronous signals and inter-clock data paths explicitly.
- For FIFO reads, verify FWFT versus standard-read latency and align `valid` with `dout`.
- For AXI-Stream, verify `TVALID`, `TREADY`, `TDATA`, `TLAST` and packet/frame semantics.
- For ADC/DAC paths, record sample rate, bit width, coding format, clock source and analog input/output range.
- For DSP blocks, document fixed-point format, coefficient quantization, scaling, saturation/truncation, pipeline latency and resource use.
- Before IP migration or regeneration, record Vivado version and preserve the original `.xci`, block design and generated reports.

## 8. Contest-oriented design preference

Prefer:

- bare-metal PS control unless Linux is genuinely required
- PL real-time streaming for deterministic DSP
- parameterized RTL/IP with simple register control
- ILA-observable internal signals
- repeatable test vectors from Python/MATLAB
- a working baseline first, then optimization

Avoid introducing Linux, HLS, complex software stacks or large refactors unless they directly reduce contest risk.

## 9. Communication style

Answer in Chinese unless asked otherwise.

For hardware questions, give an explicit conclusion first, then evidence, wiring/steps, risks and a verification method. Distinguish clearly among:

- confirmed from local sources
- inferred from evidence
- general engineering recommendation
- unresolved and requiring measurement or schematic verification
