`timescale 1ns/1ps

// Random slot tokens against a behavioral MDU with arbitrary latency.
module execution_control_tb;
    import execute_pkg::*;
    logic clk = 0, rst_n = 0, cancel = 0;
    logic slot_valid = 0, mdu_en = 0, stage_ready = 0;
    logic mdu_req_ready = 0, mdu_rsp_valid = 0;
    logic [31:0] mdu_result = 0;
    ex_mem_t computed, executed, expected;
    wire slot_ready, stage_valid, mdu_req_valid, mdu_rsp_ready;
    execution_control dut (.*);
    always #5 clk = ~clk;

    logic [31:0] seed = 32'h16161616, token;
    logic outstanding, kill, downstream;
    integer delay, requests_for_token, cycle;
    integer tokens = 0, m_tokens = 0, requests = 0, cancels = 0, busy_cancels = 0, refused = 0;
    initial begin
        outstanding = 0;
        delay = 0;
        token = 0;
        requests_for_token = 0;
        computed = '0;
        for (cycle=0; cycle<40000; cycle++) begin
            @(negedge clk);
            seed = {seed[30:0],seed[31]^seed[21]^seed[1]^seed[0]};
            if (!slot_valid) begin
                slot_valid = seed[0] | seed[1];
                mdu_en = seed[2];
                token = token + 32'h01000193;
                requests_for_token = 0;
            end
            // Every payload bit pattern derives from the token.
            computed = {8{token ^ 32'h5bd1e995}};
            rst_n = cycle > 2 && seed[12:5] != 0;
            cancel = seed[20:15] == 0;
            kill = cancel || !rst_n;
            downstream = seed[4:3] != 0;
            stage_ready = downstream && !kill;
            mdu_req_ready = seed[13];
            mdu_rsp_valid = outstanding && delay == 0 && !kill;
            mdu_result = mdu_rsp_valid ? ~token : 32'hxxxxxxxx;
            @(posedge clk);
            if (mdu_req_valid !== (slot_valid && mdu_en && !outstanding && !kill))
                $fatal(1,"cycle %0d request",cycle);
            if (mdu_rsp_ready !== (slot_valid && outstanding && stage_ready))
                $fatal(1,"cycle %0d response ready",cycle);
            if (!kill) begin
                if (stage_valid !== (slot_valid && (!mdu_en || mdu_rsp_valid)) ||
                    slot_ready !== (stage_ready && (!mdu_en || mdu_rsp_valid)))
                    $fatal(1,"cycle %0d stage handshake",cycle);
                expected = computed;
                if (mdu_en) expected.result = ~token;
                if (stage_valid && executed !== expected) $fatal(1,"cycle %0d payload",cycle);
                if (mdu_rsp_valid && !stage_ready) refused++;
            end else if (slot_ready !== 0) $fatal(1,"consumed while cancelled");

            if (kill) begin
                cancels++;
                busy_cancels += outstanding;
                outstanding = 0;
                #1 slot_valid = 0;
            end else begin
                if (outstanding && delay > 0) delay--;
                if (mdu_req_valid && mdu_req_ready) begin
                    requests++;
                    requests_for_token++;
                    outstanding = 1;
                    delay = seed[25:22];
                end
                if (slot_valid && slot_ready) begin
                    if (requests_for_token != mdu_en) $fatal(1,"requests per instruction");
                    tokens++;
                    m_tokens += mdu_en;
                    outstanding = 0;
                    #1 slot_valid = 0;
                end
            end
        end
        if (busy_cancels < 50 || refused < 50 || requests != m_tokens + busy_cancels + outstanding)
            $fatal(1,"accounting %0d %0d %0d",requests,m_tokens,busy_cancels);
        $display("PASS: execution_control %0d instructions %0d MDU %0d requests %0d cancelled in flight",
                 tokens,m_tokens,requests,busy_cancels);
        $finish;
    end
endmodule
