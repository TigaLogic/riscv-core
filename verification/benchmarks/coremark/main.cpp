#include "Vcoremark_tb.h"
#include <cstdio>
#include <cstdlib>
#include <cstdint>

int main(int argc, char **argv) {
    if (argc != 5) return 2;
    Vcoremark_tb dut;
    dut.hz = std::stoul(argv[1]);
    dut.iterations = std::stoul(argv[2]);
    dut.seed = std::stoul(argv[3]);
    const uint64_t limit = std::stoull(argv[4]);
    uint64_t start = 0, ticks = 0, first = 0, elapsed = 0;
    uint64_t commits = 0, mul = 0, div = 0, events[4] = {}, buckets[5] = {};
    unsigned requests = 0, markers = 0, exits = 0;
    for (uint64_t n = 0; n < limit; ++n) {
        dut.rst_n = n >= 4;
        dut.clk = 0;
        dut.eval();
        if (dut.rst_n) {
            if (dut.stopped) {
                dut.final();
                if (!dut.ebreak_stop || exits != 1 || requests != 2 || markers != 2 ||
                    ticks != elapsed || !commits) {
                    std::fprintf(stderr, "Invalid stop pc=%x requests=%u markers=%u exits=%u\n",
                                 dut.stop_pc, requests, markers, exits);
                    return 1;
                }
                std::printf("RTL cycles=%lu retired=%lu mul=%lu div=%lu", ticks, commits, mul, div);
                for (auto x : events) std::printf(" %lu", x);
                for (auto x : buckets) std::printf(" %lu", x);
                std::puts("");
                return 0;
            }
            if (dut.tx) std::putchar(dut.wdata);
            if (dut.exit_write && (++exits != 1 || dut.wdata != 0)) return 1;
            if (dut.timer_request) {
                if (++requests == 1) start = n;
                else ticks = n - start;
            }
            // Both timer loads have identical request-to-retirement latency.
            // Count [first load retirement, second load retirement).
            if (dut.timer_retire) {
                if (++markers == 1) first = n;
                else elapsed = n - first;
            }
            if (markers == 1) {
                const bool signals[] = {bool(dut.mdu_wait), bool(dut.mem_wait),
                                        bool(dut.load_wait), bool(dut.redirect)};
                int bucket = 4;
                for (int i = 3; i >= 0; --i) {
                    if (signals[i]) { ++events[i]; bucket = i; }
                }
                if (dut.retired) {
                    ++commits;
                    if ((dut.instr & 0xfe00007f) == 0x02000033)
                        ++((dut.instr & 0x4000) ? div : mul);
                } else ++buckets[bucket];
            }
        }
        dut.clk = 1;
        dut.eval();
    }
    std::fprintf(stderr, "Cycle limit reached\n");
    return 1;
}
