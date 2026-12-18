# RV32IM CPU — Codex development handoff

## Current scope
Complete **Task 02.1 — Instruction Memory (IMEM)** for the RV32IM single-cycle CPU. The target FPGA is PYNQ-Z2 (XC7Z020). The architecture diagrams are v0.1 design drafts, not verified implementation results. The IMEM draft has 26 directed self-checks and its expected vectors were checked against a Python reference model; no HDL simulation or FPGA synthesis has been run yet.

## Inputs
- `architecture/`: system diagram, detailed datapath diagram, editable draw.io source.
- `Task_02_1_Instruction_Memory/`: RTL draft, specification, testbench, memory images, simulation script.

## Instructions
1. Inspect the existing repository, AGENTS.md, naming conventions, tools, and current git status. Preserve unrelated changes. Integrate only the necessary files from the task folder; do not blindly replace an existing README or project configuration.
2. Review and implement IMEM against the specification. Keep the 32-bit byte address / instruction output / fault interface, default 256-word depth, combinational read, configurable base, correct full-offset range and alignment checks, and word-oriented memory initialization. Do not add PC, decoder, AXI, cache, DDR, or a pipeline.
3. Review the architecture and draft for inconsistencies. If a port or architecture change is necessary, explain it and ask before changing it.
4. Run the self-checking HDL testbench using an available simulator. Fix any issues and rerun until all 26 supplied checks pass; add justified edge cases as appropriate. Keep the supplied test intent intact. Capture commands, actual output, waveform, and any limitations. Do not substitute a reference-model or syntax check for HDL simulation.
5. If Vivado is installed and licensed as required, run an out-of-context synthesis for the XC7Z020 target (PYNQ-Z2: xc7z020clg400-1) and record actual memory inference, LUT/FF/BRAM utilization and synthesis warnings. Because the design uses combinational reads, do not assume BRAM inference. If synthesis cannot run, clearly mark it pending; do not pretend results exist.
6. Update the module specification and verification notes to reflect actual RTL, tests, and open issues. Provide a concise final report listing changed files, test status (including pass/fail counts), synthesis status, remaining concerns, and the proposed next task.
7. Stop after Task 02.1 and wait for the user's review before moving to Task 02.2. Do not commit or push without explicit direction.

## Acceptance
- RTL conforms to the agreed ports and behavior.
- All executed HDL self-checks pass; no invalid aligned or misaligned address aliases into ROM.
- Evidence is saved under the existing repository's appropriate verification/docs locations.
- Any synthesis, simulation or integration limitation is honestly reported.
