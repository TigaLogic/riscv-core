// Assertions included by the core testbench. Icarus has no bind, so they use
// hierarchical names. Values are sampled at the edge, before RTL updates.
// Every instruction entering IF/ID gets a number that follows it to WB.
`define CHECK(NAME, COND) \
    assert (COND) else $fatal(1,"pass %0d case %0d assertion %s",pass,id,NAME);

localparam integer IFID = 0, IDEX = 1, EXMEM = 2, MEMWB = 3;
wire [3:0] slot_full = {dut.slots.mem_wb.occupied,dut.slots.ex_mem.occupied,
                        dut.slots.id_ex.occupied,dut.slots.if_id.occupied};
wire [3:0] slot_in = {dut.slots.mem_wb.in_valid && dut.slots.mem_wb.in_ready,
                      dut.slots.ex_mem.in_valid && dut.slots.ex_mem.in_ready,
                      dut.slots.id_ex.in_valid && dut.slots.id_ex.in_ready,
                      dut.slots.if_id.in_valid && dut.slots.if_id.in_ready};
wire [3:0] slot_out = {dut.slots.mem_wb.out_valid && dut.slots.mem_wb.out_ready,
                       dut.slots.ex_mem.out_valid && dut.slots.ex_mem.out_ready,
                       dut.slots.id_ex.out_valid && dut.slots.id_ex.out_ready,
                       dut.slots.if_id.out_valid && dut.slots.if_id.out_ready};
// WB keeps the instruction that raised stop. All younger slots are cleared.
wire [3:0] slot_flush = {1'b0,{3{dut.stop}}};

logic [3:0] full, held;
logic [64:0] ifid_q;
logic [$bits(id_ex_t)-1:0] idex_q;
logic [$bits(ex_mem_t)-1:0] exmem_q;
logic [$bits(mem_wb_t)-1:0] memwb_q;
integer number [0:3];
integer next_number, last_number, slot;
logic [63:0] token [0:7];           // {pc,instr} by instruction number
logic [31:0] used_a [0:3], used_b [0:3], issued_a, issued_b;
logic [31:0] arch [0:31];           // written only by retirement
logic [31:0] fetch_expected, retire_expected;
logic [6:0] retired_op;
logic reads_a, reads_b;

// Data RAM: a separate copy, and the writes that have not retired yet.
logic [31:0] ram_copy [0:WORDS-1];
logic [31:0] event_word [0:7], event_data [0:7], ram_old, ram_mask;
logic [3:0] event_strobe [0:7];
integer events_in, events_out, accesses, ram_index;
logic ram_read_back, ram_written;

integer checked_numbers = 0, checked_holds = 0, checked_operands = 0, checked_cancels = 0, checked_blocked = 0;
integer checked_fetches = 0, checked_writes = 0, checked_ram_reads = 0, checked_arrays = 0;

function automatic logic [31:0] lanes(input logic [3:0] strobe);
    lanes = {{8{strobe[3]}},{8{strobe[2]}},{8{strobe[1]}},{8{strobe[0]}}};
endfunction

always @(posedge clk) begin
    if (!rst_n) begin
        full = 0;
        held = 0;
        next_number = 0;
        last_number = -1;
        fetch_expected = 0;
        retire_expected = 0;
        events_in = 0;
        events_out = 0;
        accesses = 0;
        ram_read_back = 0;
        for (slot=0; slot<32; slot++) arch[slot] = slot == 0 ? 0 : 32'hxxxxxxxx;
    end else begin
        // Slots: occupancy follows the handshakes and a blocked slot is stable.
        `CHECK("slot occupancy", slot_full === full)
        `CHECK("IF/ID hold", !held[IFID] || dut.slots.if_id.out_data === ifid_q)
        `CHECK("ID/EX hold", !held[IDEX] || dut.slots.id_ex.out_data === idex_q)
        `CHECK("EX/MEM hold", !held[EXMEM] || dut.slots.ex_mem.out_data === exmem_q)
        `CHECK("MEM/WB hold", !held[MEMWB] || dut.slots.mem_wb.out_data === memwb_q)
        checked_holds += held != 0;
        held = full & ~slot_out & ~slot_flush;
        ifid_q = dut.slots.if_id.out_data;
        idex_q = dut.slots.id_ex.out_data;
        exmem_q = dut.slots.ex_mem.out_data;
        memwb_q = dut.slots.mem_wb.out_data;

        // Program order: older instructions are always further ahead.
        for (slot=0; slot<4; slot++)
            if (full[slot]) begin
                `CHECK("instruction order", number[slot] > last_number || slot != MEMWB)
                `CHECK("slot order", slot == MEMWB || !full[slot+1] || number[slot+1] < number[slot])
            end
        `CHECK("IF/ID identity", !full[IFID] ||
               {dut.id_pc,dut.id_instr} === token[number[IFID] & 7])
        `CHECK("ID/EX identity", !full[IDEX] ||
               {dut.slots.resident.pc,dut.slots.resident.instr} === token[number[IDEX] & 7])
        `CHECK("EX/MEM identity", !full[EXMEM] ||
               {dut.operation.pc,dut.operation.instr} === token[number[EXMEM] & 7])
        `CHECK("MEM/WB identity", !full[MEMWB] ||
               {dut.commit.pc,dut.commit.instr} === token[number[MEMWB] & 7])

        // Nothing younger than a visible fault may act.
        if (dut.cancel_ex) begin
            checked_cancels++;
            `CHECK("cancelled EX", {dut.redirect_valid,slot_in[EXMEM],slot_in[IDEX],slot_in[IFID],
                                    dut.mdu_req_valid} === 0)
        end
        `CHECK("request after stop", !dut.stop || {d_req_valid,dmem.ram.en,slot_in[MEMWB]} === 0)

        // A blocked retirement sink holds both normal instructions and faults.
        if (dut.wb_valid && !commit_ready) begin
            checked_blocked++;
            `CHECK("retirement while blocked", {retire.retire_valid,slot_out[MEMWB]} === 0)
        end

        // Data requests: legal, and exactly one per completed access.
        if (d_req_valid)
            `CHECK("data address", d_addr >= 32'h10000 && d_addr < 32'h18000)
        accesses += dmem.ram.en;
        if (slot_in[MEMWB]) begin
            `CHECK("one access", accesses == ((dut.completed.mem_rmask | dut.completed.mem_wstrb) != 0))
            accesses = 0;
        end

        // The RAM output is the word before the edge and holds while waiting.
        if (dmem.occupied && ram_read_back) begin
            `CHECK("RAM read data", dmem.ram.rdata === ram_old)
            checked_ram_reads++;
        end
        if (dmem.ram.en) begin
            ram_index = dmem.ram.word_addr;
            ram_old = ram_copy[ram_index];
            ram_read_back = 1;
            if (|dmem.ram.wstrb) begin
                `CHECK("store data known", ^(dmem.ram.wdata & lanes(dmem.ram.wstrb)) !== 1'bx)
                ram_mask = lanes(dmem.ram.wstrb);
                ram_copy[ram_index] = (ram_old & ~ram_mask) | (dmem.ram.wdata & ram_mask);
                event_word[events_in & 7] = ram_index;
                event_strobe[events_in & 7] = dmem.ram.wstrb;
                event_data[events_in & 7] = dmem.ram.wdata & ram_mask;
                events_in++;
            end
        end

        // Retirement follows next_pc, and used the architectural operands.
        if (retire.retire_valid) begin
            `CHECK("retirement PC", retire.retire_pc === retire_expected)
            retire_expected = retire.retire_next_pc;
            last_number = number[MEMWB];
            checked_numbers++;
            retired_op = retire.retire_instr[6:0];
            reads_b = retired_op == 7'h33 || retired_op == 7'h63 || retired_op == 7'h23;
            reads_a = reads_b || retired_op == 7'h13 || retired_op == 7'h03 || retired_op == 7'h67;
            `CHECK("rs1 operand", !reads_a || used_a[MEMWB] === arch[retire.retire_instr[19:15]])
            `CHECK("rs2 operand", !reads_b || used_b[MEMWB] === arch[retire.retire_instr[24:20]])
            checked_operands += reads_a + reads_b;
            if (retire.retire_rd_we) arch[retire.retire_rd_addr] = retire.retire_rd_data;
            // Each RAM write belongs to exactly one retired store, in order.
            if (|retire.retire_mem_wstrb) begin
                `CHECK("store without RAM write", events_out < events_in)
                `CHECK("RAM write differs from store",
                       event_word[events_out & 7] === {19'b0,retire.retire_mem_addr[14:2]} &&
                       event_strobe[events_out & 7] === retire.retire_mem_wstrb &&
                       event_data[events_out & 7] ===
                           (retire.retire_mem_wdata & lanes(retire.retire_mem_wstrb)))
                events_out++;
                checked_writes++;
            end
        end
        if (fault_info.fault)
            `CHECK("RAM write without store", events_out == events_in)

        // Advance the instruction numbers with the slots.
        if (dut.mdu_req_valid && dut.mdu_req_ready)
            {issued_a,issued_b} = {dut.operands.rs1_data,dut.operands.rs2_data};
        if (slot_in[MEMWB]) begin
            number[MEMWB] = number[EXMEM];
            used_a[MEMWB] = used_a[EXMEM];
            used_b[MEMWB] = used_b[EXMEM];
        end
        if (slot_in[EXMEM]) begin
            number[EXMEM] = number[IDEX];
            used_a[EXMEM] = dut.operands.mdu_en ? issued_a : dut.operands.rs1_data;
            used_b[EXMEM] = dut.operands.mdu_en ? issued_b : dut.operands.rs2_data;
        end
        if (slot_in[IDEX]) number[IDEX] = number[IFID];
        if (slot_in[IFID]) begin
            // No stale response, gap or repeat after a redirect.
            `CHECK("fetch sequence", dut.fetch_pc === fetch_expected)
            checked_fetches++;
            fetch_expected = fetch_expected + 4;
            number[IFID] = next_number;
            token[next_number & 7] = {dut.fetch_pc,dut.fetch_instr};
            next_number++;
        end
        if (dut.redirect_valid) fetch_expected = dut.redirect_pc;
        full = ~slot_flush & (slot_in | (full & ~slot_out));
    end
    ram_written = rst_n && dmem.ram.en === 1'b1 && |dmem.ram.wstrb;
end

// After the edge, the array itself must hold the merged word.
always @(negedge clk)
    if (ram_written)
        `CHECK("RAM array after write", dmem.ram.mem[ram_index] === ram_copy[ram_index])

task automatic copy_ram;
    integer i;
    for (i=0; i<WORDS; i++) ram_copy[i] = dmem.ram.mem[i];
endtask

// A write outside the monitored port would only show up here.
task automatic compare_ram;
    integer i;
    begin
        for (i=0; i<WORDS; i++)
            `CHECK("final RAM array", dmem.ram.mem[i] === ram_copy[i])
        checked_arrays++;
    end
endtask

task automatic report_checks;
    begin
        if (checked_numbers == 0 || checked_holds == 0 || checked_operands == 0 ||
            checked_cancels == 0 || checked_blocked == 0 || checked_fetches == 0 || checked_writes == 0 ||
            checked_ram_reads == 0 || checked_arrays == 0) $fatal(1,"unused assertion");
        $display("Assertions: %0d fetched %0d retired %0d operands %0d held %0d cancelled %0d blocked cycles",
                 checked_fetches,checked_numbers,checked_operands,checked_holds,checked_cancels,
                 checked_blocked);
        $display("Data RAM: %0d writes matched to stores %0d read-data checks %0d full comparisons",
                 checked_writes,checked_ram_reads,checked_arrays);
    end
endtask
`undef CHECK
