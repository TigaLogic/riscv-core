`timescale 1ns/1ps

// Records retirement and actual data RAM accesses for each program.
// The Python checker compares both files with the reference and Lab 02.
module rv32i_pipeline_regression_tb;
    import decode_pkg::*;
    import execute_pkg::*;
    import memory_pkg::*;
    import control_pkg::*;

    parameter bit ENABLE_M = 1'b0;
    // Each program is followed by its nonzero data words. The rest is zero.
    parameter bit DATA_IMAGE = 1'b0;
    localparam integer WORDS = 8192;
    localparam integer PASSES = 4;
    // 0 no stalls, in lockstep with the system top. 1 and 2 random stalls.
    // 3 random stalls with a reset in the middle of the program.
    integer pass;
    logic clk = 0, rst_n = 0, sys_rst_n = 0;
    always #5 clk = ~clk;

    fault_t fault_info, stopped, sys_fault, boot_fault;
    retire_t retire, sys_retire, boot_retire;

    logic allow_ireq = 1, allow_irsp = 1, allow_dreq = 1, allow_drsp = 1, commit_ready = 1;
    wire i_req_valid, i_ram_ready, i_ram_valid, i_rsp_ready, i_error;
    wire d_req_valid, d_ram_ready, d_ram_valid, d_rsp_ready;
    wire [31:0] i_pc, i_instr, d_addr, d_wdata, d_rdata;
    wire [3:0] d_wstrb;
    wire i_req_ready = i_ram_ready && allow_ireq;
    wire d_req_ready = d_ram_ready && allow_dreq;

    rv32im_pipeline_core #(.ENABLE_M(ENABLE_M)) dut (
        .clk(clk), .rst_n(rst_n),
        .imem_req_valid(i_req_valid), .imem_req_ready(i_req_ready), .imem_req_pc(i_pc),
        .imem_rsp_valid(i_ram_valid && allow_irsp), .imem_rsp_ready(i_rsp_ready),
        .imem_rsp_instr(i_instr), .imem_rsp_error(i_error),
        .dmem_req_valid(d_req_valid), .dmem_req_ready(d_req_ready),
        .dmem_req_addr(d_addr), .dmem_req_wdata(d_wdata), .dmem_req_wstrb(d_wstrb),
        .dmem_rsp_valid(d_ram_valid && allow_drsp), .dmem_rsp_ready(d_rsp_ready),
        .dmem_rsp_rdata(d_rdata),
        .commit_ready(commit_ready), .fault_info(fault_info), .retire(retire)
    );
    instruction_memory_adapter imem (
        .clk(clk), .rst_n(rst_n), .req_valid(i_req_valid && allow_ireq), .req_ready(i_ram_ready),
        .req_pc(i_pc), .rsp_valid(i_ram_valid), .rsp_ready(i_rsp_ready && allow_irsp),
        .rsp_instr(i_instr), .rsp_error(i_error)
    );
    data_memory_adapter dmem (
        .clk(clk), .rst_n(rst_n), .req_valid(d_req_valid && allow_dreq), .req_ready(d_ram_ready),
        .req_addr(d_addr), .req_wdata(d_wdata), .req_wstrb(d_wstrb),
        .rsp_valid(d_ram_valid), .rsp_ready(d_rsp_ready && allow_drsp), .rsp_rdata(d_rdata)
    );

    rv32im_pipeline_system #(.ENABLE_M(ENABLE_M)) sys (
        .clk(clk), .rst_n(sys_rst_n), .fault_info(sys_fault), .retire(sys_retire)
    );
    // Control transfers reject bit 1 in EX. Reach the independent fetch
    // alignment guard with a misaligned reset vector.
    rv32im_pipeline_system #(.RESET_PC(2)) boot (
        .clk(clk), .rst_n(rst_n), .fault_info(boot_fault), .retire(boot_retire)
    );
    integer boot_faults = 0;
    always @(posedge clk) begin
        if ({boot.imem.rom.en,boot.dmem.ram.en,boot_retire.retire_valid} !== 0)
            $fatal(1,"misaligned reset vector escaped");
        if (rst_n && boot_fault.fault === 1) begin
            boot_faults++;
            if (boot_fault !== {1'b1,INSTR_MISALIGNED,32'd2,32'd0,32'd2,1'b0})
                $fatal(1,"incorrect fetch fault");
        end
    end

    integer images, trace_fd, bus_fd, cases, id, words, index, cycles, order_count, holds;
    integer stores, retired_stores, limit;
    integer load_waits = 0, redirects = 0, resets = 0, busy_resets = 0, commits = 0;
    integer stall_ireq = 0, stall_irsp = 0, stall_dreq = 0, stall_drsp = 0, stall_wb = 0;
    // MDU transactions, counted at the handshakes seen by the core.
    logic mdu_busy, retired_m;
    logic [31:0] mdu_pc;
    integer mdu_age, mdu_latency, issues, m_commits;
    integer total_issues = 0, mdu_cycles = 0, drained = 0, drained_ram = 0, mdu_resets = 0;
    integer mdu_load_waits = 0, mdu_refused = 0, entries;
    logic [31:0] data_image [0:WORDS-1];
    logic [31:0] code, seed, held_pc, first_word;
    logic [67:0] held_data;
    logic i_held, d_held, logging;
    logic [31:0] shadow [0:31];
    integer mem_fd;
    // +REPLAY_PASS and +REPLAY_CASE rerun one program with its original stalls.
    // A replay is for debugging: it skips the coverage checks and prints no PASS.
    integer replay_pass, replay_case, time_fd;
    logic replay;
    `include "pipeline_checks.svh"

    task automatic drive;
        begin
            seed = {seed[30:0],seed[31]^seed[21]^seed[1]^seed[0]};
            if (pass == 0)
                {allow_ireq,allow_irsp,allow_dreq,allow_drsp,commit_ready} = 5'h1f;
            else if (pass == 2) begin   // long data and retirement stalls, busy fetch
                allow_ireq = seed[0] | seed[9];
                allow_irsp = seed[1] | seed[10];
                allow_dreq = seed[2] & seed[11];
                allow_drsp = seed[3] & seed[12];
                commit_ready = seed[4] & seed[13];
            end else
                {allow_ireq,allow_irsp,allow_dreq,allow_drsp,commit_ready} = seed[4:0];
        end
    endtask

    task automatic load_case;
        integer i;
        begin
            if (DATA_IMAGE)
                for (i=0; i<WORDS; i++) dmem.ram.mem[i] = data_image[i];
            else begin
                dmem.ram.mem[0] = 32'h80ff7f01;
                dmem.ram.mem[WORDS-1] = 32'h12345678;
            end
            // Unwritten registers must never reach a compared field.
            for (i=1; i<32; i++) begin
                dut.decode.rf.regs[i] = 32'hxxxxxxxx;
                shadow[i] = 32'hxxxxxxxx;
            end
            copy_ram();
        end
    endtask

    // Sample before the edge. Inputs change on the falling edge.
    task automatic sample;
        begin
            @(posedge clk);
            if (^{retire.retire_valid,fault_info.fault,i_req_valid,d_req_valid,dmem.ram.en,
                  imem.rom.en,dut.decode.rf.reg_write,dut.redirect_valid,dut.stop} === 1'bx)
                $fatal(1,"pass %0d case %0d unknown control",pass,id);
            if ((i_held && {i_req_valid,i_pc} !== {1'b1,held_pc}) ||
                (d_held && {d_req_valid,d_addr,d_wdata,d_wstrb} !== {1'b1,held_data}))
                $fatal(1,"pass %0d case %0d stalled request changed",pass,id);
            i_held = i_req_valid && !i_req_ready;
            d_held = d_req_valid && !d_req_ready;
            held_pc = i_pc;
            held_data = {d_addr,d_wdata,d_wstrb};
            if (dmem.ram.en !== (d_req_valid && d_req_ready))
                $fatal(1,"data request handshake");
            if (dut.decode.rf.reg_write !== retire.retire_rd_we ||
                (retire.retire_rd_we && (!retire.retire_valid || retire.retire_rd_addr == 0 ||
                 {dut.decode.rf.rd,dut.decode.rf.wb_data} !==
                 {retire.retire_rd_addr,retire.retire_rd_data})))
                $fatal(1,"pass %0d case %0d RF write differs from retirement",pass,id);
            if (retire.retire_rd_we) shadow[retire.retire_rd_addr] = retire.retire_rd_data;
            if (pass == 0 && {retire,fault_info} !== {sys_retire,sys_fault})
                $fatal(1,"case %0d system top differs from core",id);
            // One request per M instruction, a fixed latency, and no movement
            // of the owner until its result transfers. Older stages may drain.
            retired_m = retire.retire_valid && retire.retire_instr[6:0] == 7'h33 &&
                        retire.retire_instr[31:25] == 1;
            if (mdu_busy) begin
                mdu_age++;
                mdu_cycles++;
                // Older instructions are fault-free once a request is issued.
                if (dut.cancel_ex !== 0) $fatal(1,"pass %0d case %0d issued MDU cancelled",pass,id);
                if (dut.mdu_req_valid !== 0 || dut.operands.pc !== mdu_pc || dut.slots.idex_valid !== 1)
                    $fatal(1,"pass %0d case %0d MDU owner moved or repeated",pass,id);
                if (dut.mdu_rsp_valid !== (mdu_age >= mdu_latency))
                    $fatal(1,"pass %0d case %0d MDU latency %0d",pass,id,mdu_age);
                drained += retire.retire_valid;
                drained_ram += dmem.ram.en;
                if (dut.mdu_rsp_valid && dut.mdu_rsp_ready) begin
                    if (!dut.execute_valid || !dut.execute_ready) $fatal(1,"MDU result lost");
                    mdu_busy = 0;
                end else if (dut.execute_valid !== 0 && !dut.mdu_rsp_valid)
                    $fatal(1,"EX advanced without the MDU result");
            end else if (dut.mdu_req_valid && dut.mdu_req_ready) begin
                if (dut.cancel_ex) $fatal(1,"request while cancelled");
                mdu_busy = 1;
                mdu_age = 0;
                mdu_pc = dut.operands.pc;
                mdu_latency = !dut.operands.funct3[2] ? 3 : dut.operands.rs2_data == 0 ? 2 : 19;
                issues++;
                total_issues++;
            end
            m_commits += retired_m;
            mdu_load_waits += dut.slots.id_load_wait && dut.decoded.mdu_en;
            mdu_refused += dut.mdu_rsp_valid && !dut.mdu_rsp_ready;
            if (dut.stop && {d_req_valid,dut.redirect_valid,retire.retire_valid} !== 0)
                $fatal(1,"pass %0d case %0d effect after stop",pass,id);

            if (logging) begin
                cycles++;
                if (cycles > 10000 || order_count > 10000)
                    $fatal(1,"pass %0d case %0d timeout",pass,id);
                if (retire.retire_order !== order_count) $fatal(1,"retirement order");
                stall_ireq += i_req_valid && !allow_ireq;
                stall_irsp += i_ram_valid && !allow_irsp;
                stall_dreq += d_req_valid && !allow_dreq;
                stall_drsp += d_ram_valid && !allow_drsp;
                stall_wb += dut.wb_valid && !commit_ready;
                if (pass == 0) begin
                    load_waits += dut.slots.id_load_wait && !dut.redirect_valid;
                    redirects += dut.redirect_valid;
                end
                if (dmem.ram.en) begin
                    $fdisplay(bus_fd,"%0d %0d %h %h %h",pass,id,dmem.ram.word_addr,
                              dmem.ram.wstrb,dmem.ram.wdata);
                    stores += |dmem.ram.wstrb;
                end
                if (retire.retire_valid) begin
                    // The RAM write always precedes retirement of its store.
                    retired_stores += |retire.retire_mem_wstrb;
                    if (retired_stores > stores) $fatal(1,"store retired before its write");
                    $fdisplay(trace_fd,"%0d %0d %0d %h %h %h %h %h %h %h %h %h %h %h %h",
                        pass,id,cycles,retire.retire_order,retire.retire_pc,retire.retire_instr,
                        retire.retire_next_pc,retire.retire_rd_we,retire.retire_rd_addr,
                        retire.retire_rd_data,retire.retire_mem_addr,retire.retire_mem_rmask,
                        retire.retire_mem_wstrb,retire.retire_mem_rdata,retire.retire_mem_wdata);
                    if (replay) $fdisplay(time_fd,"%0d %0d",$time,order_count);
                    order_count++;
                    commits++;
                    cycles = 0;
                end
            end
            @(negedge clk);
        end
    endtask

    task automatic reset_dut;
        begin
            rst_n = 0;
            sys_rst_n = 0;
            i_held = 0;
            d_held = 0;
            mdu_resets += mdu_busy === 1;
            mdu_busy = 0;
            issues = 0;
            m_commits = 0;
            #1;
            if ({i_req_valid,d_req_valid,imem.rom.en,dmem.ram.en,retire.retire_valid,
                 dut.decode.rf.reg_write} !== 0) $fatal(1,"effect during reset");
            @(posedge clk);
            @(negedge clk);
            if (fault_info !== 0 || retire.retire_order !== 0) $fatal(1,"reset state");
        end
    endtask

    task automatic run_case;
        begin
            load_case();
            if (pass == 0) begin
                if (DATA_IMAGE)
                    for (index=0; index<WORDS; index++) sys.dmem.ram.mem[index] = data_image[index];
                else begin
                    sys.dmem.ram.mem[0] = 32'h80ff7f01;
                    sys.dmem.ram.mem[WORDS-1] = 32'h12345678;
                end
            end
            if (pass == 3) begin
                // Abandon a partial run, then restart from a clean image.
                rst_n = 1;
                // Longer programs start with constants, so reset them later too.
                limit = 4 + (DATA_IMAGE ? seed[15:8] : seed[12:8]);
                repeat (limit) begin
                    drive();
                    sample();
                end
                resets++;
                busy_resets += dut.mem_valid || imem.occupied || dmem.occupied;
                reset_dut();
                load_case();
            end
            rst_n = 1;
            sys_rst_n = pass == 0;
            order_count = 0;
            cycles = 0;
            stores = 0;
            retired_stores = 0;
            logging = 1;
            while (!fault_info.fault) begin
                drive();
                sample();
            end
            logging = 0;
            if (replay) $fdisplay(time_fd,"%0d %0d",$time,order_count);
            stopped = fault_info;
            first_word = dmem.ram.mem[0];
            {allow_ireq,allow_irsp,allow_dreq,allow_drsp,commit_ready} = 5'h1f;
            for (holds=0; holds<8; holds++) begin
                sample();
                if (fault_info !== stopped || retire.retire_order !== order_count ||
                    {dmem.ram.en,retire.retire_valid} !== 0 || dmem.ram.mem[0] !== first_word)
                    $fatal(1,"pass %0d case %0d unstable halt",pass,id);
            end
            // No fault can become visible behind an issued M instruction,
            // so every request belongs to a retired one.
            if (issues != m_commits) $fatal(1,"pass %0d case %0d issues %0d commits %0d",
                                            pass,id,issues,m_commits);
            compare_ram();
            // Final contents for the reference comparison.
            if (DATA_IMAGE)
                for (index=0; index<WORDS; index++)
                    if (dmem.ram.mem[index] !== 0)
                        $fdisplay(mem_fd,"%0d %0d %h %h",pass,id,index[15:0],dmem.ram.mem[index]);
            for (index=1; index<32; index++)
                if (dut.decode.rf.regs[index] !== shadow[index])
                    $fatal(1,"pass %0d case %0d x%0d",pass,id,index);
            $fdisplay(trace_fd,"%0d %0d %0d halt %h %h %h %h %h %h %h",pass,id,cycles,
                stopped.fault_cause,stopped.fault_pc,stopped.fault_instr,
                stopped.fault_addr,stopped.fault_instr_valid,first_word,dmem.ram.mem[WORDS-1]);
        end
    endtask

    initial begin
        trace_fd = $fopen("trace.txt","w");
        bus_fd = $fopen("bus.txt","w");
        mem_fd = $fopen("memory.txt","w");
        replay = $value$plusargs("REPLAY_CASE=%d",replay_case);
        if (replay) begin
            if (!$value$plusargs("REPLAY_PASS=%d",replay_pass)) replay_pass = 0;
            time_fd = $fopen("timeline.txt","w");
        end
        if (!trace_fd || !bus_fd || !mem_fd) $fatal(1,"output files");
        i_held = 0;
        d_held = 0;
        logging = 0;
        @(negedge clk);
        for (pass=0; pass<PASSES; pass++) begin
            images = $fopen("images.txt","r");
            if (!images || $fscanf(images,"%d",cases) != 1 || cases < 1)
                $fatal(1,"invalid regression input");
            for (id=0; id<cases; id++) begin
                seed = 32'h6d2b79f5 ^ (id * 32'h01000193) ^ (pass << 28);
                reset_dut();
                if ($fscanf(images,"%d",words) != 1 || words < 1 || words > WORDS)
                    $fatal(1,"invalid image size");
                // Unused locations hold an illegal word.
                for (index=0; index<WORDS; index++) begin
                    code = 0;
                    if (index < words) begin
                        if ($fscanf(images,"%h",code) != 1) $fatal(1,"short image");
                    end
                    imem.rom.mem[index] = code;
                    if (pass == 0) sys.imem.rom.mem[index] = code;
                end
                if (DATA_IMAGE) begin
                    for (index=0; index<WORDS; index++) data_image[index] = 0;
                    if ($fscanf(images,"%d",entries) != 1) $fatal(1,"missing data image");
                    repeat (entries) begin
                        if ($fscanf(images,"%d %h",index,code) != 2 || index < 0 || index >= WORDS)
                            $fatal(1,"invalid data image");
                        data_image[index] = code;
                    end
                end
                if (!replay || (pass == replay_pass && id == replay_case)) run_case();
            end
            $fclose(images);
        end
        $fclose(trace_fd);
        $fclose(bus_fd);
        $fclose(mem_fd);
        if (replay) begin
            $fclose(time_fd);
            if (replay_pass < 0 || replay_pass >= PASSES || replay_case < 0 || replay_case >= cases)
                $fatal(1,"no such pass or case");
            $display("REPLAY: pass %0d case %0d, %0d commits",replay_pass,replay_case,commits);
            $finish;
        end
        report_checks();
        if (ENABLE_M ? (drained == 0 || drained_ram == 0 || mdu_resets == 0 ||
                         mdu_load_waits == 0 || mdu_refused == 0) : total_issues != 0)
            $fatal(1,"MDU coverage: drained %0d RAM %0d resets %0d load waits %0d refused %0d requests %0d",
                   drained,drained_ram,mdu_resets,mdu_load_waits,mdu_refused,total_issues);
        if (ENABLE_M)
            $display("MDU load-use waits %0d. Cycles with a result blocked by EX/MEM %0d",
                     mdu_load_waits,mdu_refused);
        if (ENABLE_M)
            $display("MDU requests %0d busy cycles %0d. While busy: %0d older retirements %0d RAM accesses. Resets in flight %0d",
                     total_issues,mdu_cycles,drained,drained_ram,mdu_resets);
        if (boot_faults == 0 || busy_resets == 0) $fatal(1,"missing directed coverage");
        $display("Stalled cycles: ireq %0d irsp %0d dreq %0d drsp %0d wb %0d",
                 stall_ireq,stall_irsp,stall_dreq,stall_drsp,stall_wb);
        $display("Unstalled pass: %0d load-use waits %0d redirects. Resets %0d, %0d with work in flight",
                 load_waits,redirects,resets,busy_resets);
        $display("PASS: rv32i_pipeline_regression %0d passes %0d cases %0d commits",PASSES,cases,commits);
        $finish;
    end
endmodule
