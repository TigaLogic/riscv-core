"""Supplement existing Icarus tests with a passive second top. Run from repo root."""
import argparse
from pathlib import Path
import shutil
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument("core", choices=["single_cycle", "multi_cycle", "pipeline5"])
parser.add_argument("out", type=Path)
parser.add_argument("--suite", type=Path, required=True)
args = parser.parse_args()
core, out = args.core, args.out.resolve()
out.mkdir(parents=True, exist_ok=False)
root = Path.cwd()
legacy = core == "pipeline5" and (root / "rv32im-pipeline/scripts/rtl.f").exists()
config = root / ("rv32im-pipeline/scripts" if legacy else f"configs/{core}")
tb = root / ("rv32im-pipeline/verification" if legacy else f"verification/cores/{core}")
programs = tb / "programs" if legacy else root / "software/tests" / core
sources = [(config.parent if legacy else root) / line for line in
           (config / "rtl.f").read_text().splitlines() if line]
flags = []
if core == "single_cycle":
    top = "rv32im_system_top_tb"
    images = out / "verification/programs"
    images.mkdir(parents=True)
    for suffix in ("test.hex", "expected.txt"):
        shutil.copy(programs / ("rv32im_core_" + suffix), images)
    monitor = """
    for (genvar i=0; i<20; i++) begin
        always @(posedge TB.clk[i])
            $fdisplay(edges,"%0d %h",i,{TB.rst[i],TB.debug_pc[i],TB.rf_we[i],
                TB.dmem_ren[i],TB.dmem_wen[i],TB.dmem_wstrb[i],TB.mdu_result[i]});
        always @(posedge TB.clk[i]) begin
            #1;
            $fwrite(regs,"%0d",i);
            for (integer r=1; r<32; r++) $fwrite(regs," %h",TB.rf_state[i][r]);
            $fdisplay(regs);
            for (integer w=0; w<256; w++) $fdisplay(ram,"%h",TB.mem_state[i][w]);
        end
    end"""
else:
    if core == "pipeline5":
        top = "rv32i_pipeline_regression_tb"
        checker = "rv32im_pipeline_hazards.py"
        flags = [f"-P{top}.ENABLE_M=1", f"-P{top}.DATA_IMAGE=1"]
        rf = "dut.decode.rf"
        signals = """i_pc,i_req_valid,i_req_ready,i_ram_valid,i_rsp_ready,d_req_valid,
            d_req_ready,d_ram_valid,d_rsp_ready,d_wstrb,dut.redirect_valid,dut.id_valid,
            dut.ex_valid,dut.mem_valid,dut.wb_valid,dut.wb_reg_write,dut.mdu_req_valid,
            dut.mdu_req_ready,dut.mdu_rsp_valid,dut.mdu_rsp_ready"""
    else:
        top = "rv32im_regression_tb"
        checker = "rv32im_regression.py"
        rf = "dut.core.dp.rf"
        signals = """dut.core.state,dut.core.pc,dut.imem_en,dut.dmem_en,dut.dmem_wstrb,
            dut.core.ctrl.reg_write,dut.core.ctrl.mdu_start,dut.core.mdu_busy,dut.core.mdu_done"""
    cmd = ["python3", "-B", programs / checker]
    suite_flag = [] if core == "pipeline5" else ["--suite"]
    subprocess.run([*cmd, "prepare", *suite_flag, args.suite.resolve()], cwd=out, check=True)
    monitor = """
    bit halted;
    always @(posedge TB.clk) begin
        $fdisplay(edges,"%h",{TB.rst_n,TB.retire.retire_valid,SIGNALS});
        if (TB.rst_n && TB.id>=0 && TB.fault_info.fault && !halted) begin
            $fwrite(regs,"%0d",TB.id);
            for (integer r=1; r<32; r++) $fwrite(regs," %h",TB.RF.regs[r]);
            $fdisplay(regs);
        end
        halted = TB.rst_n && TB.fault_info.fault;
    end""".replace("RF", rf).replace("SIGNALS", ",".join("TB."+s.strip() for s in signals.split(",")))
    if core == "pipeline5":
        # Pass 3 can halt during its discarded prefix. Sample the first
        # hold cycle of the completed run only, as the original checker does.
        monitor = monitor.replace("!halted", "!halted && TB.holds==0 && !TB.logging")
    flags.extend(["-I", tb / "assertions"])

observer = out / "observe.sv"
observer.write_text("""`timescale 1ns/1ps
module observe;
    integer edges,regs,ram;
    initial begin
        edges=$fopen("clocks.txt","w");
        regs=$fopen("registers.txt","w");
        ram=$fopen("array.txt","w");
        if (!edges || !regs || !ram) $fatal(1,"observer output");
    end
""" + monitor.replace("TB.", top + ".") + "\nendmodule\n")
subprocess.run(["iverilog", "-g2012", "-Wall", "-s", top, "-s", "observe", *flags,
                "-o", "observe.vvp", *sources, tb / "tb" / (top + ".sv"), observer],
               cwd=out, check=True)
subprocess.run(["vvp", "observe.vvp"], cwd=out, check=True)
if core != "single_cycle":
    subprocess.run([*cmd, "check"], cwd=out, check=True)
counts = {"single_cycle": 271, "multi_cycle": 224, "pipeline5": 154 * 4}
rows = (out / "registers.txt").read_text().splitlines()
if len(rows) != counts[core] or any(len(line.split()) != 32 for line in rows):
    raise SystemExit(f"unexpected register snapshots: {len(rows)}")
print("RF snapshots", len(rows))
