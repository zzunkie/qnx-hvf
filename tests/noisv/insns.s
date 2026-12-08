// Encodings for test_noisv.c, produced by the host assembler. The order must
// match the cases[] table there. Never executed.
	.text
	.globl	_insns
	.p2align 2
_insns:
	// accepted: LDR/STR (immediate) with writeback
	str	w1, [x2], #4
	str	x3, [x4, #-16]!
	ldr	w5, [x6], #8
	ldrb	w7, [x8, #1]!
	ldrh	w9, [x10], #2
	ldrsb	x11, [x12], #1
	ldrsh	w13, [x14, #2]!
	ldrsw	x15, [x16], #4
	strb	wzr, [x1], #1
	ldr	x0, [x1, #-256]!
	str	x0, [x1], #255
	// accepted: pairs
	stp	w1, w2, [x3]
	stp	x1, x2, [x3, #16]!
	ldp	x4, x5, [x6], #-32
	ldp	w7, w8, [x9, #8]
	ldpsw	x10, x11, [x12], #8
	ldpsw	x1, x2, [x3, #-8]!
	stnp	x1, x2, [x3, #16]
	ldnp	w1, w2, [x3]
	stp	xzr, xzr, [x4]
	ldp	x1, x2, [x3, #-512]!
	ldp	x1, x2, [x3, #504]
	// rejected
	str	x1, [sp], #8
	ldp	x1, x2, [sp]
	ldr	q0, [x1], #16
	ldp	q0, q1, [x1]
	ldr	x1, [x2]
	ldr	x1, [x2, x3]
	ldur	x1, [x2, #3]
	ldtr	x1, [x2]
	.inst	0x69000861	// stgp x1, x2, [x3]
	.inst	0xf8800c20	// size=3 opc=2 pre-index: unallocated
	.inst	0x68400861	// ldnp with opc=01: unallocated
	.inst	0xb8c00420	// size=2 opc=3 post-index: unallocated
	.globl	_insns_end
_insns_end:
