/*
 * Unit test for hvf-noisv.h, the decoder QEMU's HVF backend uses for MMIO
 * data aborts that come without an instruction syndrome. Instruction words
 * come from the host assembler (insns.s), so the test checks the decoder
 * against real encodings rather than against its own bit patterns.
 *   cc -arch arm64 -I<dir with hvf-noisv.h> test_noisv.c insns.s && ./a.out
 */
#include <inttypes.h>
#include <stdio.h>
#include <string.h>

#include "hvf-noisv.h"

extern const uint32_t insns[], insns_end[];

/* name, accepted, load, pair, esize, sext, rt, rt2, rn, writeback, post, imm */
static const struct {
	const char *name;
	bool ok;
	HvfNoIsvAccess want;
} cases[] = {
	{"str w1, [x2], #4", 1, {0, 0, 4, 0, 1, 0, 2, 1, 1, 4}},
	{"str x3, [x4, #-16]!", 1, {0, 0, 8, 0, 3, 0, 4, 1, 0, -16}},
	{"ldr w5, [x6], #8", 1, {1, 0, 4, 0, 5, 0, 6, 1, 1, 8}},
	{"ldrb w7, [x8, #1]!", 1, {1, 0, 1, 0, 7, 0, 8, 1, 0, 1}},
	{"ldrh w9, [x10], #2", 1, {1, 0, 2, 0, 9, 0, 10, 1, 1, 2}},
	{"ldrsb x11, [x12], #1", 1, {1, 0, 1, 64, 11, 0, 12, 1, 1, 1}},
	{"ldrsh w13, [x14, #2]!", 1, {1, 0, 2, 32, 13, 0, 14, 1, 0, 2}},
	{"ldrsw x15, [x16], #4", 1, {1, 0, 4, 64, 15, 0, 16, 1, 1, 4}},
	{"strb wzr, [x1], #1", 1, {0, 0, 1, 0, 31, 0, 1, 1, 1, 1}},
	{"ldr x0, [x1, #-256]!", 1, {1, 0, 8, 0, 0, 0, 1, 1, 0, -256}},
	{"str x0, [x1], #255", 1, {0, 0, 8, 0, 0, 0, 1, 1, 1, 255}},
	{"stp w1, w2, [x3]", 1, {0, 1, 4, 0, 1, 2, 3, 0, 0, 0}},
	{"stp x1, x2, [x3, #16]!", 1, {0, 1, 8, 0, 1, 2, 3, 1, 0, 16}},
	{"ldp x4, x5, [x6], #-32", 1, {1, 1, 8, 0, 4, 5, 6, 1, 1, -32}},
	{"ldp w7, w8, [x9, #8]", 1, {1, 1, 4, 0, 7, 8, 9, 0, 0, 8}},
	{"ldpsw x10, x11, [x12], #8", 1, {1, 1, 4, 64, 10, 11, 12, 1, 1, 8}},
	{"ldpsw x1, x2, [x3, #-8]!", 1, {1, 1, 4, 64, 1, 2, 3, 1, 0, -8}},
	{"stnp x1, x2, [x3, #16]", 1, {0, 1, 8, 0, 1, 2, 3, 0, 0, 16}},
	{"ldnp w1, w2, [x3]", 1, {1, 1, 4, 0, 1, 2, 3, 0, 0, 0}},
	{"stp xzr, xzr, [x4]", 1, {0, 1, 8, 0, 31, 31, 4, 0, 0, 0}},
	{"ldp x1, x2, [x3, #-512]!", 1, {1, 1, 8, 0, 1, 2, 3, 1, 0, -512}},
	{"ldp x1, x2, [x3, #504]", 1, {1, 1, 8, 0, 1, 2, 3, 0, 0, 504}},
	{"str x1, [sp], #8", 0, {0}},
	{"ldp x1, x2, [sp]", 0, {0}},
	{"ldr q0, [x1], #16", 0, {0}},
	{"ldp q0, q1, [x1]", 0, {0}},
	{"ldr x1, [x2]", 0, {0}},
	{"ldr x1, [x2, x3]", 0, {0}},
	{"ldur x1, [x2, #3]", 0, {0}},
	{"ldtr x1, [x2]", 0, {0}},
	{"stgp x1, x2, [x3]", 0, {0}},
	{"unallocated size=3 opc=2 pre-index", 0, {0}},
	{"ldnp with opc=01", 0, {0}},
	{"unallocated size=2 opc=3 post-index", 0, {0}},
};

static int fails;

static void check(int cond, const char *what, const char *name, uint32_t insn)
{
	if (!cond) {
		printf("FAIL %-36s %08" PRIx32 "  %s\n", name, insn, what);
		fails++;
	}
}

#define FIELD(f) check(got.f == c->want.f, #f, c->name, insn)

int main(void)
{
	size_t n = (size_t)(insns_end - insns), ncases = sizeof cases / sizeof cases[0];

	if (n != ncases) {
		printf("FAIL insns.s has %zu words, the table %zu cases\n", n, ncases);
		return 1;
	}
	for (size_t i = 0; i < n; i++) {
		const typeof(cases[0]) *c = &cases[i];
		uint32_t insn = insns[i];
		HvfNoIsvAccess got;
		bool ok;

		memset(&got, 0, sizeof got);
		ok = hvf_noisv_decode(insn, &got);
		check(ok == c->ok, ok ? "accepted, should be rejected" : "rejected, should be accepted",
		      c->name, insn);
		if (!ok || !c->ok)
			continue;
		FIELD(load); FIELD(pair); FIELD(esize); FIELD(sext); FIELD(rt);
		FIELD(rt2); FIELD(rn); FIELD(writeback); FIELD(post_index); FIELD(imm);
	}

	/* Placement: a pair whose abort is for its second register. */
	{
		HvfNoIsvAccess a;
		uint64_t ipa0 = 0;
		hvf_noisv_decode(insns[12], &a);           /* stp x1, x2, [x3, #16]! */
		check(hvf_noisv_first_ipa(&a, 0x1000, 0x1018, 0x9018, &ipa0) && ipa0 == 0x9010,
		      "second-register abort placed wrong", "first_ipa pair", insns[12]);
		check(hvf_noisv_first_ipa(&a, 0x1000, 0x1010, 0x9010, &ipa0) && ipa0 == 0x9010,
		      "first-register abort placed wrong", "first_ipa pair", insns[12]);
		check(!hvf_noisv_first_ipa(&a, 0x1000, 0x1020, 0x9020, &ipa0),
		      "far outside the access accepted", "first_ipa pair", insns[12]);
		hvf_noisv_decode(insns[0], &a);            /* str w1, [x2], #4 (post) */
		check(hvf_noisv_first_ipa(&a, 0x2000, 0x2000, 0x8000, &ipa0) && ipa0 == 0x8000,
		      "post-index placed wrong", "first_ipa post", insns[0]);
		check(!hvf_noisv_first_ipa(&a, 0x2000, 0x2004, 0x8004, &ipa0),
		      "post-index far after writeback accepted", "first_ipa post", insns[0]);
	}

	printf("%s: %zu encodings, %d failures\n", fails ? "FAIL" : "PASS", n, fails);
	return fails != 0;
}
