#include "coremark.h"
#include <stdarg.h>

#define REG(offset) (*(volatile ee_u32 *)(0x17f00u + (offset)))
ee_u32 default_num_contexts = 1;
volatile ee_s32 seed1_volatile, seed2_volatile, seed3_volatile;
volatile ee_s32 seed4_volatile, seed5_volatile;
static CORE_TICKS begin, end;

void portable_init(core_portable *port, int *argc, char **argv) {
    (void)argc;
    (void)argv;
    seed1_volatile = REG(12);
    seed2_volatile = seed1_volatile;
    seed3_volatile = 0x66;
    seed4_volatile = REG(8);
    seed5_volatile = ALL_ALGORITHMS_MASK;
    port->portable_id = 1;
}

void portable_fini(core_portable *port) { port->portable_id = 0; }
void start_time(void) { begin = REG(0); }
void stop_time(void) { end = REG(0); }
CORE_TICKS get_time(void) { return end - begin; }
secs_ret time_in_secs(CORE_TICKS ticks) { return (double)ticks / REG(4); }

static void emit(char c) { REG(16) = (unsigned char)c; }

static void number(unsigned value, unsigned base, unsigned width) {
    char buf[12];
    unsigned n = 0;
    do {
        buf[n++] = "0123456789abcdef"[value % base];
        value /= base;
    } while (value || n < width);
    while (n) emit(buf[--n]);
}

// Only the format subset used by the single-context benchmark is needed.
int ee_printf(const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    while (*fmt) {
        if (*fmt != '%') { emit(*fmt++); continue; }
        ++fmt;
        if (*fmt == 's') {
            const char *s = va_arg(ap, const char *);
            while (*s) emit(*s++);
        } else if (*fmt == 'f') {
            double f = va_arg(ap, double);
            unsigned whole = (unsigned)f;
            unsigned fraction = (unsigned)((f - whole) * 1000000.0 + 0.5);
            number(whole + fraction / 1000000, 10, 1);
            emit('.');
            number(fraction % 1000000, 10, 6);
        } else if (*fmt == '0' && fmt[1] == '4' && fmt[2] == 'x') {
            number(va_arg(ap, unsigned), 16, 4);
            fmt += 2;
        } else if (*fmt == 'l' && fmt[1] == 'u') {
            number(va_arg(ap, unsigned long), 10, 1);
            ++fmt;
        } else if (*fmt == 'd' || *fmt == 'u') {
            number(va_arg(ap, unsigned), 10, 1);
        } else {
            REG(20) = 1;
            break;
        }
        ++fmt;
    }
    va_end(ap);
    return 0;
}
