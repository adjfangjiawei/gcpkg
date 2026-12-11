#include <z3.h>
#include <cstdio>

int main() {
    unsigned maj = 0, min = 0, bld = 0, rev = 0;
    Z3_get_version(&maj, &min, &bld, &rev);
    Z3_config cfg = Z3_mk_config();
    Z3_context ctx = Z3_mk_context(cfg);
    Z3_del_config(cfg);
    Z3_solver s = Z3_mk_solver(ctx);
    Z3_solver_inc_ref(ctx, s);
    Z3_sort int_sort = Z3_mk_int_sort(ctx);
    Z3_ast x = Z3_mk_const(ctx, Z3_mk_string_symbol(ctx, "x"), int_sort);
    Z3_ast c42 = Z3_mk_int(ctx, 42, int_sort);
    Z3_solver_assert(ctx, s, Z3_mk_eq(ctx, x, c42));
    Z3_lbool res = Z3_solver_check(ctx, s);
    std::printf("z3 %u.%u.%u sat=%d\n", maj, min, bld, res == Z3_L_TRUE ? 1 : 0);
    Z3_solver_dec_ref(ctx, s);
    Z3_del_context(ctx);
    return res == Z3_L_TRUE ? 0 : 1;
}
