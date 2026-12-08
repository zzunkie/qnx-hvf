/* i01_fixed_channel with a budget of its own: CMakeLists.txt sets
 * QNX_HVF_INVERSIONS=500 in this test's ENVIRONMENT property, so the 300 ms
 * it is held stays within its budget and the test passes.
 * expect-not: waited
 */
#include "i01_fixed_channel.c"
