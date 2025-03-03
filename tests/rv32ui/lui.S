// lui.S -- rv32ui LUI instruction test
#include "test_macros.h"

TEST_SUITE_BEGIN
    TEST_CASE_NUM(2)
    lui t0, 0x00000          // 0
    CHECK_EQ(2, t0, 0x00000000)

    TEST_CASE_NUM(3)
    lui t0, 0xfffff          // 0xfffff000
    CHECK_EQ(3, t0, 0xfffff000)

    TEST_CASE_NUM(4)
    lui t0, 0x7ffff          // 0x7ffff000
    CHECK_EQ(4, t0, 0x7ffff000)

    TEST_CASE_NUM(5)
    lui t0, 0x80000          // 0x80000000
    CHECK_EQ(5, t0, 0x80000000)

    TEST_CASE_NUM(6)
    lui t0, 0x12345          // 0x12345000
    CHECK_EQ(6, t0, 0x12345000)
TEST_SUITE_END
