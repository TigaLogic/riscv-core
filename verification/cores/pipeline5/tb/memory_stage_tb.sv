`timescale 1ns/1ps

module memory_stage_tb;
    import execute_pkg::*;
    import memory_pkg::*;
`ifdef HIGH_WINDOW
    localparam logic [31:0] BASE = 32'hffff_8000;
`else
    localparam logic [31:0] BASE = 32'h10000;
`endif
    localparam logic [31:0] LIMIT = BASE + 32'h8000;
    logic clk = 0, rst_n = 0, in_valid = 0, out_ready = 0;
    logic allow_req = 0, allow_rsp = 0;
    ex_mem_t executed;
    mem_wb_t completed, held;
    wire in_ready, out_valid, req_valid, rsp_ready;
    wire [31:0] req_addr, req_wdata, rsp_rdata;
    wire [3:0] req_wstrb;
    wire ram_ready, ram_valid;
    wire req_ready = allow_req && ram_ready;
    wire rsp_valid = allow_rsp && ram_valid;
    memory_stage #(.DMEM_BASE(BASE)) dut (.*);
    data_memory_adapter #(.DMEM_BASE(BASE)) adapter (
        .clk(clk), .rst_n(rst_n), .req_valid(req_valid && allow_req),
        .req_ready(ram_ready), .req_addr(req_addr), .req_wdata(req_wdata),
        .req_wstrb(req_wstrb), .rsp_valid(ram_valid),
        .rsp_ready(rsp_ready && allow_rsp), .rsp_rdata(rsp_rdata)
    );

    integer requests = 0, writes = 0, responses = 0, transfers = 0;
    integer cases = 0, rejected = 0;
    always #5 clk = ~clk;
    always @(posedge clk) begin
        if (req_valid && req_ready) requests++;
        if (adapter.ram.en && |adapter.ram.wstrb) writes++;
        if (rsp_valid && rsp_ready) responses++;
        if (out_valid && out_ready) transfers++;
        if (rst_n && (adapter.ram.en !== (req_valid && req_ready) ||
            in_ready !== (out_valid && out_ready) && in_valid))
            $fatal(1,"handshake mismatch");
    end

    task automatic tick;
        @(posedge clk);
        #1;
    endtask

    task automatic start_op(input logic wr, input logic [2:0] kind,
                            input logic [31:0] addr, data);
        executed = '0;
        executed.pc = 32'h40;
        executed.next_pc = 32'h44;
        executed.instr = wr ? 32'h0020a023 : 32'h0000a183;
        executed.funct3 = kind;
        executed.mem_addr = addr;
        executed.store_data = data;
        executed.mem_read = !wr;
        executed.mem_write = wr;
        executed.rd = wr ? 0 : 3;
        executed.reg_write = !wr;
        in_valid = 1;
        out_ready = 0;
        allow_req = 0;
        allow_rsp = 0;
    endtask

    // Golden bytes are updated independently of the hardware write data.
    logic [7:0] reference [0:32767];
    task automatic access_word(input logic wr, input logic [2:0] kind,
                               input logic [31:0] addr, data,
                               input integer req_wait, rsp_wait, wb_wait);
        integer width_bytes, offset, i, before_req, before_wr, before_rsp, before_wb;
        logic [3:0] mask;
        logic [31:0] lanes, value, raw;
        begin
            start_op(wr,kind,addr,data);
            offset = addr - BASE;
            width_bytes = 1 << kind[1:0];
            mask = 0;
            lanes = 0;
            value = 0;
            for (i=0; i<width_bytes; i++) begin
                mask[addr[1:0]+i] = 1;
                lanes[8*(addr[1:0]+i)+:8] = data[8*i+:8];
                if (wr)
                    reference[offset+i] = data[8*i+:8];
                else
                    value[8*i+:8] = reference[offset+i];
            end
            if (!kind[2] && width_bytes == 1 && value[7]) value[31:8] = '1;
            if (!kind[2] && width_bytes == 2 && value[15]) value[31:16] = '1;
            for (i=0; i<4; i++)
                raw[8*i+:8] = reference[(offset & ~3)+i];
            before_req = requests;
            before_wr = writes;
            before_rsp = responses;
            before_wb = transfers;
            #1;
            for (i=0; i<=req_wait; i++) begin
                if ({req_valid,req_addr,req_wstrb,req_wdata,out_valid,rsp_ready} !==
                    {1'b1,addr,wr ? mask : 4'b0,wr ? lanes : 32'b0,2'b00})
                    $fatal(1,"request %h kind=%d",addr,kind);
                if (i < req_wait) tick();
            end
            allow_req = 1;
            tick();
            if (ram_valid !== 1 || requests != before_req+1 || writes != before_wr+wr ||
                adapter.ram.mem[offset>>2] !== raw)
                $fatal(1,"RAM acceptance %h",addr);
            if (!wr && rsp_rdata !== raw) $fatal(1,"sync read %h",addr);
            out_ready = 1;
            #1;
            repeat (rsp_wait) begin
                if ({req_valid,out_valid,in_ready} !== 0) $fatal(1,"early completion");
                tick();
            end
            allow_rsp = 1;
            out_ready = 0;
            #1;
            held = completed;
            if ({out_valid,completed.pc,completed.next_pc,completed.instr,completed.rd,
                completed.reg_write,completed.mem_addr,completed.mem_rmask,completed.mem_wstrb,
                completed.mem_rdata,completed.mem_wdata} !==
                {1'b1,executed.pc,executed.next_pc,executed.instr,executed.rd,
                 executed.reg_write,addr,wr ? 4'b0 : mask,wr ? mask : 4'b0,
                 wr ? 32'b0 : raw,wr ? lanes : 32'b0} ||
                 (!wr && completed.result !== value))
                $fatal(1,"payload %h kind=%d got=%h expected=%h",addr,kind,completed.result,value);
            repeat (wb_wait) begin
                if ({req_valid,rsp_ready,in_ready,out_valid} !== 4'b0001 || completed !== held)
                    $fatal(1,"WB stall");
                tick();
            end
            out_ready = 1;
            #1;
            if ({req_valid,rsp_ready,in_ready,out_valid} !== 4'b0111 || completed !== held)
                $fatal(1,"release");
            tick();
            in_valid = 0;
            #1;
            if (requests != before_req+1 || responses != before_rsp+1 ||
                transfers != before_wb+1 || writes != before_wr+wr || ram_valid || out_valid)
                $fatal(1,"duplicate or lost transaction");
            cases++;
        end
    endtask

    task automatic reject(input logic wr, input logic [2:0] kind, input logic [31:0] addr,
                          input logic alignment);
        start_op(wr,kind,addr,32'hdeadbeef);
        allow_req = 1;
        allow_rsp = 1;
        #1;
        held = completed;
        repeat (3) begin
            if ({req_valid,out_valid,completed.reg_write,completed.mem_rmask,completed.mem_wstrb,
                 completed.load_access,completed.store_access,completed.load_misaligned,
                 completed.store_misaligned,completed.mem_addr} !==
                {1'b0,1'b1,1'b0,8'b0,!wr && !alignment,wr && !alignment,
                 !wr && alignment,wr && alignment,addr} || completed !== held)
                $fatal(1,"fault %h kind=%d",addr,kind);
            tick();
        end
        out_ready = 1;
        tick();
        in_valid = 0;
        rejected++;
    endtask

    integer lane, f, i;
    logic [31:0] random_bits = 32'h8512cdef;
    initial begin
        executed = '0;
        tick();
        rst_n = 1;
        access_word(1,2,BASE,32'h80ff7f01,5,4,6);
        access_word(1,2,LIMIT-4,32'hfecdaa80,0,0,0);
        for (f=0; f<8; f++) begin
            if (f==0 || f==1 || f==2 || f==4 || f==5)
                for (lane=0; lane<4; lane++) begin
                    if (lane % (1 << (f & 3)) == 0) begin
                        access_word(0,f[2:0],BASE+lane,0,lane,0,2);
                        access_word(0,f[2:0],LIMIT-4+lane,0,0,2,lane);
                    end else begin
                        reject(0,f[2:0],BASE+lane,1);
                        if (f<3) reject(1,f[2:0],BASE+lane,1);
                    end
                end
        end
        for (f=0; f<3; f++)
            for (lane=0; lane<4; lane=lane+(1<<f)) begin
                access_word(1,f[2:0],BASE+lane,32'haabbccdd,2,3,4);
                access_word(0,2,BASE,0,0,0,0);
            end
        for (i=0; i<2; i++) begin
            reject(i[0],0,BASE-1,0);
            reject(i[0],0,LIMIT,0);
            reject(i[0],2,BASE-32'h8000,0);
            reject(i[0],2,LIMIT+1,1);
        end
        for (i=0; i<128; i++) begin
            random_bits = {random_bits[30:0],random_bits[31]^random_bits[21]^random_bits[1]^random_bits[0]};
            access_word(random_bits[0],0,BASE+{30'b0,random_bits[2:1]},random_bits,
                        random_bits[5:3],random_bits[8:6],random_bits[11:9]);
        end
        // Fault from EX with memory enables already suppressed.
        executed = '0;
        executed.store_misaligned = 1;
        executed.mem_addr = LIMIT+1;
        in_valid = 1;
        #1;
        if ({req_valid,out_valid,completed.store_misaligned,completed.store_access} !== 4'b0110)
            $fatal(1,"prior fault");
        tick();
        executed = '0;
        executed.result = 32'h12345678;
        executed.rd = 5;
        executed.reg_write = 1;
        #1;
        if ({out_valid,req_valid,completed.reg_write,completed.result} !== {3'b101,32'h12345678})
            $fatal(1,"ALU bypass");
        tick();

        // Keep valid asserted across a store and a load to the same word.
        start_op(1,2,BASE,32'hf1234567);
        allow_req = 1;
        allow_rsp = 1;
        out_ready = 1;
        tick();
        if ({out_valid,in_ready,req_valid,completed.mem_wstrb} !== 7'b1101111)
            $fatal(1,"store acknowledgment");
        tick();
        start_op(0,2,BASE,0);
        executed.rd = 0;
        executed.reg_write = 0;
        allow_req = 1;
        allow_rsp = 1;
        out_ready = 1;
        #1;
        if ({req_valid,out_valid} !== 2'b10) $fatal(1,"next request");
        tick();
        if ({out_valid,in_ready,req_valid,completed.reg_write,completed.result} !==
            {4'b1100,32'hf1234567}) $fatal(1,"load x0 after store");
        tick();
        cases = cases + 2;
        {reference[3],reference[2],reference[1],reference[0]} = 32'hf1234567;

        start_op(1,2,BASE,0);
        tick();
        rst_n = 0;
        allow_req = 1;
        tick();
        if ({req_valid,rsp_ready,out_valid,ram_valid} !== 0) $fatal(1,"reset before issue");
        rst_n = 1;
        start_op(0,2,BASE,0);
        allow_req = 1;
        tick();
        if (!ram_valid) $fatal(1,"missing pending response");
        rst_n = 0;
        tick();
        in_valid = 0;
        rst_n = 1;
        #1;
        if ({req_valid,rsp_ready,out_valid,ram_valid} !== 0) $fatal(1,"reset pending");
        access_word(0,2,BASE,0,0,0,0);
        if (cases != 173 || rejected != 20 || requests != cases+1 ||
            writes != 79 || responses != cases || transfers != cases+rejected+2)
            $fatal(1,"counts %d %d %d %d %d",cases,rejected,requests,responses,transfers);
        $display("PASS: memory_stage transactions and byte lanes %0d completed %0d rejected %0d writes",cases,rejected,writes);
        $finish;
    end
endmodule
