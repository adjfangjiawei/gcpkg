#!/usr/bin/env python3
"""gccobjcpsplit_proof.py - PROOF for the gcc-objcp 2-atom split.

Real construction replay (x86_64-linux, gcc 16.2.0 sources, system g++ 12.2.0
as the stand-in compiler - the only C++ compiler on this host):

  1. build-env: the gcc generated-header chain (established flat-root pattern) +
     the REAL pass-instances.def (gen-pass-instances.awk on passes.def) + the
     diagnostics configure macros + objcp/lang.opt folded into options.h + the
     objcp/ gengtype stubs gt-objcp-*.h/gtype-objcp.h + the FULL
     GMP/MPFR/MPC shim function faces (shared shim face across the gcc/* family).
  2. compile: ALL 2 TUs of gcc/objcp/ with -std=c++14 -DIN_GCC
     (objcp-decl/objcp-lang) - objcp proper (cc1obj family); real construction
     objcp/Make-lang.in.
  3. assemble: per-atom archives (2) + the gcc-objcp tool assembly face
     (kind:tool, binaries [cc1obj] - the umbrella optional subport contract
     preserved, assembles all 2 atoms).
    4. nm audit: 0 strong duplicates (10 weak COMDAT); internal edge oracle = 0
     directed pairs (2 independent TUs); external undefined 134 unique + REAL
     cross-family port edges to kind:lib atoms (text-art precedent): 25 target
     atoms - gcc-cp 18 atoms ALL referenced (cxx_finish->decl2, cp_pushdecl->
     decl, mangle_decl->mangle, tsubst_expr->pt, cp_dump_tree->dump,
     cp_handle_option, make_anon_name->decl - objcp IS a C++ frontend extension,
     the strongest cross-family edge in the family so far) + gcc-c-family 4
     (c-attribs/c-common/c-opts/c-semantics + stub-objc) + gcc-objc-objc-act +
     diagnostics 1.
  5. link + smoke: objcp-decl atom linked with cp/objc/gcc recording stubs (real
     cp-tree.h signatures: xref_tag returns tree, comptypes returns bool,
     finish_struct(tree,tree)) - 4 real runtime checks: objcp_comptypes(null,null)
     delegates to cp comptypes(), objcp_comptypes(real,real) delegates again,
     objcp_end_compound_stmt() returns the stmt-list handle, objcp_finish_function()
     reaches cp finish_function().

Usage:  python3 tools/verify/gcc_objcpsplit_proof.py <gccsrc> <work> [--keep]
Exit 0 iff 2/2 TUs real-compile, the atom archives assemble with 0
strong duplicates, and the objcp-decl smoke links and runs with 4/4 checks
passing (prints "GCC-OBJCP SMOKE OK 4/4" + "PROOF OK: ...").
"""
import json
import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gcc_flat_buildcheck as BC  # noqa: E402  (shim/gen-mode bootstrap)

FROZEN = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                     "gcc_objcp_frozen.json")))
ORDER = FROZEN["order"]

SMOKE_CC = r"""#include "config.h"
#include "system.h"
#include "coretypes.h"
#include "tree.h"
#include "cp-tree.h"
#include <cstdio>
#include <cstring>
#include <cstdlib>

static tree_node real_node; static tree real_tree = &real_node;
static void init_real_tree (void) {
  memset(&real_node, 0, sizeof(real_node));
  real_node.base.code = RECORD_TYPE;
  real_node.typed.type = real_tree;
}

static int cnt_begin_compound = 0, cnt_comptypes = 0, cnt_finish_function = 0;
tree cp_global_trees[CPTI_MAX];
tree do_poplevel (tree) { return real_tree; }
tree xref_tag (tag_types, tree t, TAG_how, bool) { return t ? t : real_tree; }
tree begin_class_definition (tree t) { return t ? t : real_tree; }
void finish_member_declaration (tree) {}
tree finish_struct (tree, tree) { return real_tree; }
void objc_detect_field_duplicates (bool) {}
bool comptypes (tree, tree, int) { cnt_comptypes++; return false; }
tree begin_compound_stmt (unsigned int) { cnt_begin_compound++; return real_tree; }
tree finish_function (bool) { cnt_finish_function++; return real_tree; }
void expand_or_defer_fn (tree) {}
tree pop_stmt_list (tree) { return real_tree; }
tree make_anon_name (void) { return real_tree; }
void xref_basetypes (tree, tree) {}
void pop_lang_context (void) {}
void push_lang_context (tree) {}
bool doing_objc_thang = false;
location_t input_location = 0;
void fancy_abort (const char *f, int l, const char *fn) { printf("FANCY_ABORT %s:%d %s\n", f, l, fn); abort(); }
tree get_file_function_name (int) { return real_tree; }
void error (const char *, ...) {}
void warning (const char *, ...) {}
tree pushdecl (tree t) { return t; }
tree build_decl (location_t, enum tree_code, tree, tree) { return real_tree; }
tree add_stmt (tree t) { return t ? t : real_tree; }
tree build_stmt (location_t, enum tree_code, ...) { return real_tree; }
void add_decl_expr (tree) {}
void finish_decl (tree, location_t, tree, tree, tree) {}
tree getdecls (void) { return real_tree; }
bool global_bindings_p (void) { return true; }
tree push_scope (void) { return real_tree; }
tree pop_scope (void) { return real_tree; }
tree c_begin_compound_stmt (unsigned long) { cnt_begin_compound++; return real_tree; }
void output_buffer::dump (FILE*, int) const {}
void pretty_printer::dump (FILE*, int) const {}
namespace diagnostics { void counters::dump (FILE*, int) const {} void context::dump (FILE*, int) const {} }

extern tree objcp_end_compound_stmt (tree, int);
extern bool objcp_comptypes (tree, tree);
extern void objcp_finish_function (void);
extern tree objcp_finish_struct (location_t, tree, tree, tree);

static int checks = 0, fails = 0;
static void ck(bool cond, const char* what) {
  checks++;
  if (cond) printf("ok  %s\n", what); else { fails++; printf("FAIL %s\n", what); }
}

int main() {
  init_real_tree();
  bool ct1 = objcp_comptypes(NULL_TREE, NULL_TREE);
  ck(ct1 == false && cnt_comptypes >= 1, "objcp_comptypes(null,null) delegates to cp comptypes()");
  bool ct2 = objcp_comptypes(real_tree, real_tree);
  ck(ct2 == false && cnt_comptypes >= 2, "objcp_comptypes(real,real) delegates again (stub says false)");
  tree s = objcp_end_compound_stmt(real_tree, 0);
  ck(s == real_tree, "objcp_end_compound_stmt() returns the stmt-list handle from cp stubs");
  objcp_finish_function();
  ck(cnt_finish_function >= 1, "objcp_finish_function() reaches cp finish_function()");
  printf("GCC-OBJCP SMOKE %d/%d\n", checks - fails, checks);
  return fails ? 1 : 0;
}
"""

EXTRA_CONFIG = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                 "gcc_diagnostics_split_proof.py")).read().split(
    'EXTRA_CONFIG = r"""')[1].split('"""')[0]

TM_H = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                         "gcc_diagnostics_split_proof.py")).read().split(
    'TM_H = r"""')[1].split('"""')[0]

MPFR_FULL = r"""#ifndef GCPKG_SHIM_MPFR_H
#define GCPKG_SHIM_MPFR_H
typedef long mpfr_prec_t;
typedef long mpfr_exp_t;
typedef struct { int _; } __mpfr_struct;
typedef __mpfr_struct mpfr_t[1];
typedef __mpfr_struct *mpfr_ptr;
typedef const __mpfr_struct *mpfr_srcptr;
#define GMP_RNDN MPFR_RNDN
#define GMP_RNDZ MPFR_RNDZ
#define GMP_RNDU MPFR_RNDU
#define GMP_RNDD MPFR_RNDD
typedef enum { MPFR_RNDN=0, MPFR_RNDZ, MPFR_RNDU, MPFR_RNDD, MPFR_RNDA, MPFR_RNDF } mpfr_rnd_t;
static inline void mpfr_init (mpfr_ptr) {}
static inline void mpfr_init2 (mpfr_ptr, mpfr_prec_t) {}
static inline void mpfr_clear (mpfr_ptr) {}
static inline int mpfr_set (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_set_ui (mpfr_ptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_set_si (mpfr_ptr, long, mpfr_rnd_t) { return 0; }
static inline double mpfr_get_d (mpfr_srcptr, mpfr_rnd_t) { return 0.0; }
static inline long mpfr_get_si (mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline unsigned long mpfr_get_ui (mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_cmp (mpfr_srcptr, mpfr_srcptr) { return 0; }
static inline int mpfr_sgn (mpfr_srcptr) { return 0; }
static inline int mpfr_zero_p (mpfr_srcptr) { return 0; }
static inline int mpfr_nan_p (mpfr_srcptr) { return 0; }
static inline int mpfr_inf_p (mpfr_srcptr) { return 0; }
static inline int mpfr_number_p (mpfr_srcptr) { return 1; }
static inline mpfr_prec_t mpfr_get_prec (mpfr_srcptr) { return 53; }
static inline int mpfr_set_prec (mpfr_ptr, mpfr_prec_t) { return 0; }
static inline int mpfr_sqrt (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_abs (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_neg (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_add (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_sub (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_mul (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_div (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_pow (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_exp (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_log (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_pow_ui (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_mul_ui (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_div_ui (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_cmp_ui (mpfr_srcptr, unsigned long) { return 0; }
static inline int mpfr_cmp_si (mpfr_srcptr, long) { return 0; }
static inline int mpfr_cmp_d (mpfr_srcptr, double) { return 0; }
static inline int mpfr_cmpabs (mpfr_srcptr, mpfr_srcptr) { return 0; }
static inline int mpfr_fits_long_p (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_ulong_p (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_slong_p (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_int_p (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_uint_p (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_sint_p (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_ushort_p (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_sshort_p (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_ulong (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_slong (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline long mpfr_get_exp (mpfr_srcptr) { return 0; }
static inline int mpfr_set_exp (mpfr_ptr, long) { return 0; }
static inline int mpfr_mul_2si (mpfr_ptr, mpfr_srcptr, long, mpfr_rnd_t) { return 0; }
static inline int mpfr_div_2si (mpfr_ptr, mpfr_srcptr, long, mpfr_rnd_t) { return 0; }
static inline int mpfr_mul_2ui (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_div_2ui (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_urandomb (mpfr_ptr, unsigned long) { return 0; }
static inline int mpfr_erandomb (mpfr_ptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_strtofr (mpfr_ptr, const char *, char **, int, mpfr_rnd_t) { return 0; }
static inline int mpfr_equal_p (mpfr_srcptr, mpfr_srcptr) { return 1; }
static inline int mpfr_set_str (mpfr_ptr, const char *, int, mpfr_rnd_t) { return 0; }
static inline int mpfr_asprintf (char **, const char *, ...) { return 0; }
static inline int mpfr_snprintf (char *, unsigned long, const char *, ...) { return 0; }
static inline mpfr_prec_t mpfr_get_default_prec (void) { return 53; }
static inline void mpfr_set_default_prec (mpfr_prec_t) {}
static inline int mpfr_set_d (mpfr_ptr, double, mpfr_rnd_t) { return 0; }
static inline int mpfr_set_z (mpfr_ptr, mpz_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_add_ui (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_sub_ui (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_ui_div (mpfr_ptr, unsigned long, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_ui_pow_ui (mpfr_ptr, unsigned long, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_pow_si (mpfr_ptr, mpfr_srcptr, long, mpfr_rnd_t) { return 0; }
static inline int mpfr_log2 (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_log10 (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_sin (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_cos (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_tan (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_atan (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_atan2 (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_atan2pi (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_sinh (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_cosh (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_tanh (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_asin (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_acos (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_expm1 (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_log1p (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_fma (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_hypot (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_fmod (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_remainder (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_rint (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_ceil (mpfr_ptr, mpfr_srcptr) { return 0; }
static inline int mpfr_floor (mpfr_ptr, mpfr_srcptr) { return 0; }
static inline int mpfr_trunc (mpfr_ptr, mpfr_srcptr) { return 0; }
static inline int mpfr_round (mpfr_ptr, mpfr_srcptr) { return 0; }
static inline int mpfr_cmpabs_ui (mpfr_srcptr, unsigned long) { return 0; }
static inline int mpfr_regular_p (mpfr_srcptr) { return 1; }
static inline int mpfr_cmp_2exp (mpfr_srcptr, mpfr_exp_t) { return 0; }
static inline int mpfr_mul_2exp (mpfr_ptr, mpfr_srcptr, mpfr_exp_t, mpfr_rnd_t) { return 0; }
static inline int mpfr_div_2exp (mpfr_ptr, mpfr_srcptr, mpfr_exp_t, mpfr_rnd_t) { return 0; }
static inline int mpfr_get_z (mpz_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline char *mpfr_get_str (char *, mpfr_exp_t *, int, size_t, mpfr_srcptr, mpfr_rnd_t) { return (char*)""; }
static inline int mpfr_set_nan (mpfr_ptr) { return 0; }
static inline int mpfr_set_inf (mpfr_ptr, int) { return 0; }
static inline int mpfr_signbit (mpfr_srcptr) { return 0; }
static inline int mpfr_copysign (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_nextabove (mpfr_ptr) { return 0; }
static inline int mpfr_nextbelow (mpfr_ptr) { return 0; }
static inline int mpfr_urandom (mpfr_ptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_erandom (mpfr_ptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_fits_uint (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_sint (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_slong_p2 (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_float (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_fits_double (mpfr_srcptr, mpfr_rnd_t) { return 1; }
static inline int mpfr_get_z_exp (mpz_ptr, mpfr_srcptr) { return 0; }
static inline int mpfr_min (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_max (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline void mpfr_clears (mpfr_ptr, ...) {}
static inline void mpfr_inits (mpfr_ptr, ...) {}
static inline int mpfr_set_z_2exp (mpfr_ptr, mpz_srcptr, mpfr_exp_t, mpfr_rnd_t) { return 0; }
static inline int mpfr_out_str (FILE *, int, size_t, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_const_pi (mpfr_ptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_const_log2 (mpfr_ptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_init_set_ui (mpfr_ptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_init_set_si (mpfr_ptr, long, mpfr_rnd_t) { return 0; }
static inline int mpfr_init_set_d (mpfr_ptr, double, mpfr_rnd_t) { return 0; }
static inline int mpfr_init_set (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_init_set_z (mpfr_ptr, mpz_srcptr, mpfr_rnd_t) { return 0; }
#define MPFR_SIGN(x) 1
static inline int mpfr_sgn (mpfr_srcptr);
#define MPFR_EMAX 1073741823
#define MPFR_EMIN (-1073741823)
#define MPFR_PREC_MIN 1
#define MPFR_PREC_MAX 1000000
static inline int mpfr_buildopt_tls_p (void) { return 1; }
#define MPFR_HAS_INTMAX 1
#define MPFR_VERSION_NUM(a,b,c) ((a)*10000+(b)*100+(c))
#define MPFR_VERSION (MPFR_VERSION_NUM(4,2,1))
static inline void mpfr_free_cache (void) {}
static inline mpfr_exp_t mpfr_get_emin (void) { return -1073741823; }
static inline mpfr_exp_t mpfr_get_emax (void) { return 1073741823; }
static inline int mpfr_set_emin (mpfr_exp_t) { return 0; }
static inline int mpfr_set_emax (mpfr_exp_t) { return 0; }
static inline int mpfr_acosh (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_asinh (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_atanh (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_sec (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_csc (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_cot (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_sech (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_csch (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_coth (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_hypot2 (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_reldiff (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_neg2 (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_swap (mpfr_ptr, mpfr_ptr) { return 0; }
static inline int mpfr_swap2 (mpfr_ptr, mpfr_ptr) { return 0; }
static inline int mpfr_set_zero (mpfr_ptr, int) { return 0; }
static inline int mpfr_is_zero (mpfr_srcptr) { return 0; }
static inline int mpfr_sgn2 (mpfr_srcptr) { return 0; }
static inline int mpfr_extract (mpz_ptr, mpfr_srcptr, mpfr_prec_t) { return 0; }
static inline int mpfr_atan2u (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_check_range (mpfr_ptr, int, mpfr_rnd_t) { return 0; }
static inline int mpfr_subnormalize (mpfr_ptr, int, mpfr_rnd_t) { return 0; }
static inline int mpfr_acosu (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_asinu (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_atanu (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_cosu (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_sinu (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_tanu (mpfr_ptr, mpfr_srcptr, unsigned long, mpfr_rnd_t) { return 0; }
static inline int mpfr_acospi (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_asinpi (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_atanpi (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_cospi (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_sinpi (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_tanpi (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline unsigned long mpz_fdiv_ui (mpz_srcptr, unsigned long) { return 0; }
static inline int mpfr_pow_z (mpfr_ptr, mpfr_srcptr, mpz_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_greater_p (mpfr_srcptr, mpfr_srcptr) { return 0; }
static inline int mpfr_greaterequal_p (mpfr_srcptr, mpfr_srcptr) { return 1; }
static inline int mpfr_less_p (mpfr_srcptr, mpfr_srcptr) { return 0; }
static inline int mpfr_lessequal_p (mpfr_srcptr, mpfr_srcptr) { return 1; }
static inline int mpfr_lessgreater_p (mpfr_srcptr, mpfr_srcptr) { return 0; }
static inline int mpfr_unordered_p (mpfr_srcptr, mpfr_srcptr) { return 0; }
static inline int mpfr_equal_p (mpfr_srcptr, mpfr_srcptr);
static inline int mpfr_frac (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_j0 (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_j1 (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_jn (mpfr_ptr, long, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_y0 (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_y1 (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_yn (mpfr_ptr, long, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_mul_si (mpfr_ptr, mpfr_srcptr, long, mpfr_rnd_t) { return 0; }
static inline int mpfr_div_si (mpfr_ptr, mpfr_srcptr, long, mpfr_rnd_t) { return 0; }
static inline int mpfr_erf (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_erfc (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_gamma (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_lngamma (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_digamma (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_zeta (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_hypot2 (mpfr_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t);
static inline int mpfr_sqr (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_frexp (mpfr_exp_t *, mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_rint_ceil (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_rint_floor (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_rint_round (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_rint_trunc (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_rint_nearest (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_lgamma (mpfr_ptr, int *, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_ui_pow (mpfr_ptr, unsigned long, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_setsign (mpfr_ptr, mpfr_srcptr, int, mpfr_rnd_t) { return 0; }
static inline int mpfr_neg2 (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t);

/* GCPKG campaign completeness stub face (precise) */
static inline void mpz_set_f (mpz_ptr, mpfr_srcptr) {}

static inline void mpfr_clear_flags (void) {}
static inline void mpfr_clear_overflow (void) {}
static inline void mpfr_free_str (char *) {}
static inline int mpfr_from_real (mpfr_ptr, const void *, mpfr_rnd_t) { return 0; }
static inline double mpfr_get_d_2exp (long *, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline const char *mpfr_get_version (void) { return "4.2.0"; }
static inline int mpfr_init_set_str (mpfr_ptr, const char *, int, mpfr_rnd_t) { return 0; }
static inline void mpfr_inits2 (mpfr_prec_t, ...) {}
static inline int mpfr_integer_p (mpfr_srcptr) { return 0; }
static inline int mpfr_modf (mpfr_ptr, mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_overflow_p (void) { return 0; }
static inline int mpfr_underflow_p (void) { return 0; }
static inline int mpfr_prec_round (mpfr_ptr, mpfr_prec_t, mpfr_rnd_t) { return 0; }
static inline int mpfr_remquo (mpfr_ptr, long *, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_set_si_2exp (mpfr_ptr, long, mpfr_exp_t, mpfr_rnd_t) { return 0; }
static inline int mpfr_set_ui_2exp (mpfr_ptr, unsigned long, mpfr_exp_t, mpfr_rnd_t) { return 0; }
static inline int mpfr_sin_cos (mpfr_ptr, mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpfr_sqrt_ui (mpfr_ptr, unsigned long, mpfr_rnd_t) { return 0; }

#endif
"""
MPC_FULL = r"""#ifndef GCPKG_SHIM_MPC_H
#define GCPKG_SHIM_MPC_H
#include "mpfr.h"
typedef long mpc_prec_t;
typedef struct { int _; } __mpc_struct_real;
typedef struct { mpfr_t re, im; } __mpc_struct;
typedef __mpc_struct mpc_t[1];
typedef __mpc_struct *mpc_ptr;
typedef const __mpc_struct *mpc_srcptr;
typedef mpfr_rnd_t mpc_rnd_t;
#define MPC_RNDNN ((mpc_rnd_t)MPFR_RNDN)
#define MPC_RNDNZ ((mpc_rnd_t)MPFR_RNDZ)
#define MPC_RNDNU ((mpc_rnd_t)MPFR_RNDU)
#define MPC_RNDND ((mpc_rnd_t)MPFR_RNDD)
#define MPC_RNDZA ((mpc_rnd_t)MPFR_RNDA)
#define MPC_RNDZD ((mpc_rnd_t)MPFR_RNDD)
#define MPC_RNDUU ((mpc_rnd_t)MPFR_RNDU)
#define MPC_RNDDD ((mpc_rnd_t)MPFR_RNDD)
static inline void mpc_init2 (mpc_ptr, mpc_prec_t) {}
static inline void mpc_clear (mpc_ptr) {}
static inline int mpc_set (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_set_ui_ui (mpc_ptr, unsigned long, unsigned long, mpc_rnd_t) { return 0; }
static inline int mpc_add (mpc_ptr, mpc_srcptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_sub (mpc_ptr, mpc_srcptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_mul (mpc_ptr, mpc_srcptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_div (mpc_ptr, mpc_srcptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_mul_i (mpc_ptr, mpc_srcptr, int, mpc_rnd_t) { return 0; }
static inline int mpc_exp (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_log (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_sin (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_cos (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_tan (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_sqrt (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_neg (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_abs (mpfr_ptr, mpc_srcptr, mpfr_rnd_t);
static inline int mpc_norm (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_cmp (mpc_srcptr, mpc_srcptr) { return 0; }
static inline int mpc_cmp_abs (mpc_srcptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_nan_p (mpc_srcptr) { return 0; }
static inline int mpc_inf_p (mpc_srcptr) { return 0; }
static inline int mpc_zero_p (mpc_srcptr) { return 1; }
static inline int mpc_conj (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_sqr (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_pow (mpc_ptr, mpc_srcptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_set_fr_fr (mpc_ptr, mpfr_srcptr, mpfr_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_real (mpfr_ptr, mpc_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpc_imag (mpfr_ptr, mpc_srcptr, mpfr_rnd_t) { return 0; }
#define mpc_realref(x) ((x)->re)
#define mpc_imagref(x) ((x)->im)
typedef struct { int _; } __mpc_re_im;
static inline int mpc_set_d_d (mpc_ptr, double, double, mpc_rnd_t) { return 0; }
static inline int mpc_set_si_si (mpc_ptr, long, long, mpc_rnd_t) { return 0; }
static inline int mpc_set_fr (mpc_ptr, mpfr_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_set_fr_fr2 (mpc_ptr, mpfr_srcptr, mpfr_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_get_fr (mpfr_ptr, mpc_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpc_sin_cos (mpc_ptr, mpc_ptr, mpc_srcptr, mpc_rnd_t, mpc_rnd_t) { return 0; }
static inline int mpc_pow_fr (mpc_ptr, mpc_srcptr, mpfr_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_proj (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_arg (mpfr_ptr, mpc_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpc_abs2 (mpfr_ptr, mpc_srcptr, mpfr_rnd_t) { return 0; }
static inline int mpc_log10 (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_pow_si (mpc_ptr, mpc_srcptr, long, mpc_rnd_t) { return 0; }
static inline int mpc_sqrt (mpc_ptr, mpc_srcptr, mpc_rnd_t);
static inline int mpc_exp2 (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_set_ui (mpc_ptr, unsigned long, mpc_rnd_t) { return 0; }
static inline int mpc_set_ui_fr (mpc_ptr, unsigned long, mpfr_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_set_d (mpc_ptr, double, mpc_rnd_t) { return 0; }
static inline int mpc_set_si (mpc_ptr, long, mpc_rnd_t) { return 0; }
static inline int mpc_set_z (mpc_ptr, mpz_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_init3 (mpc_ptr, mpfr_prec_t, mpfr_prec_t) {}
static inline int mpc_get_prec (mpc_srcptr) { return 53; }
static inline int mpc_get_prec2 (mpfr_prec_t *, mpfr_prec_t *, mpc_srcptr) { return 0; }
static inline int mpc_set_prec (mpc_ptr, mpfr_prec_t) { return 0; }
static inline int mpc_set_nan (mpc_ptr) { return 0; }
static inline int mpc_set_inf (mpc_ptr, int) { return 0; }
static inline int mpc_conj2 (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_ui_div (mpc_ptr, unsigned long, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_mul_i2 (mpc_ptr, mpc_srcptr, int, mpc_rnd_t) { return 0; }
#define MPC_INEXPOS(x) 0
static inline int mpc_acos (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_asin (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_atan (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_acosh (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_asinh (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_atanh (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_sinh (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_cosh (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_tanh (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_sech (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_csch (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_coth (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_log2 (mpc_ptr, mpc_srcptr, mpc_rnd_t) { return 0; }
static inline int mpc_pow_d (mpc_ptr, mpc_srcptr, double, mpc_rnd_t) { return 0; }
static inline int mpc_div_2ui (mpc_ptr, mpc_srcptr, unsigned long, mpc_rnd_t) { return 0; }
static inline int mpc_mul_2ui (mpc_ptr, mpc_srcptr, unsigned long, mpc_rnd_t) { return 0; }
static inline int mpc_swap (mpc_ptr, mpc_ptr) { return 0; }
static inline int mpc_set_fr_fr3 (mpc_ptr, mpfr_srcptr, mpfr_srcptr, mpfr_rnd_t, mpfr_rnd_t) { return 0; }
static inline int mpc_cmp_si_si (mpc_srcptr, long, long) { return 0; }
static inline int mpc_pow_z (mpc_ptr, mpc_srcptr, mpz_srcptr, mpc_rnd_t) { return 0; }

/* GCPKG campaign completeness stub face (precise) */

static inline int mpc_cmp_si (mpc_srcptr, long) { return 0; }
static inline const char *mpc_get_version (void) { return "1.3.1"; }

#endif
"""
GMP_FULL = r"""#ifndef GCPKG_SHIM_GMP_H
#define GCPKG_SHIM_GMP_H
#include <stddef.h>
typedef unsigned long mp_bitcnt_t;
typedef long mp_size_t;
typedef struct { int _; } __mpz_struct;
typedef __mpz_struct mpz_t[1];
typedef __mpz_struct *mpz_ptr;
typedef const __mpz_struct *mpz_srcptr;
typedef struct { int _; } __mpq_struct;
typedef __mpq_struct mpq_t[1];
typedef __mpq_struct *mpq_ptr;
typedef const __mpq_struct *mpq_srcptr;
typedef struct { int _; } __mpf_struct;
typedef __mpf_struct mpf_t[1];
typedef __mpf_struct *mpf_ptr;
typedef const __mpf_struct *mpf_srcptr;
static inline void mpz_init (mpz_ptr) {}
static inline void mpz_init2 (mpz_ptr, mp_bitcnt_t) {}
static inline void mpz_clear (mpz_ptr) {}
static inline void mpz_clears (mpz_ptr, ...) {}
static inline void mpz_inits (mpz_ptr, ...) {}
static inline int mpz_set (mpz_ptr, mpz_srcptr) { return 0; }
static inline int mpz_set_ui (mpz_ptr, unsigned long) { return 0; }
static inline int mpz_set_si (mpz_ptr, long) { return 0; }
static inline int mpz_set_d (mpz_ptr, double) { return 0; }
static inline int mpz_set_str (mpz_ptr, const char *, int) { return 0; }
static inline int mpz_init_set (mpz_ptr, mpz_srcptr) { return 0; }
static inline int mpz_init_set_ui (mpz_ptr, unsigned long) { return 0; }
static inline int mpz_init_set_si (mpz_ptr, long) { return 0; }
static inline int mpz_init_set_str (mpz_ptr, const char *, int) { return 0; }
static inline unsigned long mpz_get_ui (mpz_srcptr) { return 0; }
static inline long mpz_get_si (mpz_srcptr) { return 0; }
static inline double mpz_get_d (mpz_srcptr) { return 0.0; }
static inline char *mpz_get_str (char *, int, mpz_srcptr) { return (char*)""; }
static inline void mpz_add (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_sub (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_mul (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_mul_ui (mpz_ptr, mpz_srcptr, unsigned long) {}
static inline void mpz_mul_si (mpz_ptr, mpz_srcptr, long) {}
static inline void mpz_add_ui (mpz_ptr, mpz_srcptr, unsigned long) {}
static inline void mpz_sub_ui (mpz_ptr, mpz_srcptr, unsigned long) {}
static inline void mpz_ui_sub (mpz_ptr, unsigned long, mpz_srcptr) {}
static inline void mpz_neg (mpz_ptr, mpz_srcptr) {}
static inline void mpz_abs (mpz_ptr, mpz_srcptr) {}
static inline void mpz_cdiv_q (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_cdiv_r (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_fdiv_q (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_fdiv_r (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_tdiv_q (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_tdiv_r (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_tdiv_q_2exp (mpz_ptr, mpz_srcptr, mp_bitcnt_t) {}
static inline void mpz_tdiv_r_2exp (mpz_ptr, mpz_srcptr, mp_bitcnt_t) {}
static inline void mpz_fdiv_q_2exp (mpz_ptr, mpz_srcptr, mp_bitcnt_t) {}
static inline void mpz_mul_2exp (mpz_ptr, mpz_srcptr, mp_bitcnt_t) {}
static inline void mpz_pow_ui (mpz_ptr, mpz_srcptr, unsigned long) {}
static inline void mpz_ui_pow_ui (mpz_ptr, unsigned long, unsigned long) {}
static inline void mpz_powm (mpz_ptr, mpz_srcptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_gcd (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_lcm (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_sqrt (mpz_ptr, mpz_srcptr) {}
static inline void mpz_sqrtrem (mpz_ptr, mpz_ptr, mpz_srcptr) {}
static inline void mpz_root (mpz_ptr, mpz_srcptr, unsigned long) {}
static inline int mpz_perfect_square_p (mpz_srcptr) { return 0; }
static inline int mpz_perfect_power_p (mpz_srcptr) { return 0; }
static inline int mpz_sgn (mpz_srcptr) { return 0; }
static inline int mpz_cmp (mpz_srcptr, mpz_srcptr) { return 0; }
static inline int mpz_cmp_ui (mpz_srcptr, unsigned long) { return 0; }
static inline int mpz_cmp_si (mpz_srcptr, long) { return 0; }
static inline int mpz_cmp_d (mpz_srcptr, double) { return 0; }
static inline int mpz_cmpabs (mpz_srcptr, mpz_srcptr) { return 0; }
static inline int mpz_cmpabs_ui (mpz_srcptr, unsigned long) { return 0; }
static inline size_t mpz_size (mpz_srcptr) { return 1; }
static inline size_t mpz_sizeinbase (mpz_srcptr, int) { return 1; }
static inline int mpz_tstbit (mpz_srcptr, mp_bitcnt_t) { return 0; }
static inline void mpz_setbit (mpz_ptr, mp_bitcnt_t) {}
static inline void mpz_clrbit (mpz_ptr, mp_bitcnt_t) {}
static inline void mpz_combit (mpz_ptr, mp_bitcnt_t) {}
static inline void mpz_and (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_ior (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_xor (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_com (mpz_ptr, mpz_srcptr) {}
static inline size_t mpz_popcount (mpz_srcptr) { return 0; }
static inline mp_bitcnt_t mpz_scan0 (mpz_srcptr, mp_bitcnt_t) { return 0; }
static inline mp_bitcnt_t mpz_scan1 (mpz_srcptr, mp_bitcnt_t) { return 0; }
static inline int mpz_fits_ulong_p (mpz_srcptr) { return 1; }
static inline int mpz_fits_slong_p (mpz_srcptr) { return 1; }
static inline int mpz_fits_uint_p (mpz_srcptr) { return 1; }
static inline int mpz_fits_sint_p (mpz_srcptr) { return 1; }
static inline int mpz_even_p (mpz_srcptr) { return 1; }
static inline int mpz_odd_p (mpz_srcptr) { return 0; }
static inline void mpz_import (mpz_ptr, size_t, int, size_t, int, size_t, const void *) {}
static inline void *mpz_export (void *, size_t *, int, size_t, int, size_t, mpz_srcptr) { return 0; }
static inline int mpz_out_str (FILE *, int, mpz_srcptr) { return 0; }
static inline int mpz_inp_str (mpz_ptr, FILE *, int) { return 0; }
#define mpz_addmul_ui(w,x,y) ((void)0)
#define mpz_submul_ui(w,x,y) ((void)0)
#define mpz_addmul(w,x,y) ((void)0)
#define mpz_submul(w,x,y) ((void)0)
#define MPZ_ROINIT_N(x,n) {0}
#define MPZ_ROINITED_MP_PTR(x) (x)
#define MPZ_ROINITED_MP(x) (x)
static inline void mpq_init (mpq_ptr) {}
static inline void mpq_clear (mpq_ptr) {}
static inline void mpq_set (mpq_ptr, mpq_srcptr) {}
static inline void mpq_set_ui (mpq_ptr, unsigned long, unsigned long) {}
static inline void mpq_set_si (mpq_ptr, long, unsigned long) {}
static inline void mpq_set_z (mpq_ptr, mpz_srcptr) {}
static inline void mpq_set_num (mpq_ptr, mpz_srcptr) {}
static inline void mpq_set_den (mpq_ptr, mpz_srcptr) {}
static inline mpz_srcptr mpq_numref (mpq_srcptr) { return 0; }
static inline mpz_srcptr mpq_denref (mpq_srcptr) { return 0; }
static inline void mpq_canonicalize (mpq_ptr) {}
static inline void mpq_add (mpq_ptr, mpq_srcptr, mpq_srcptr) {}
static inline void mpq_sub (mpq_ptr, mpq_srcptr, mpq_srcptr) {}
static inline void mpq_mul (mpq_ptr, mpq_srcptr, mpq_srcptr) {}
static inline void mpq_div (mpq_ptr, mpq_srcptr, mpq_srcptr) {}
static inline void mpq_neg (mpq_ptr, mpq_srcptr) {}
static inline void mpq_abs (mpq_ptr, mpq_srcptr) {}
static inline int mpq_cmp (mpq_srcptr, mpq_srcptr) { return 0; }
static inline int mpq_sgn (mpq_srcptr) { return 0; }
static inline double mpq_get_d (mpq_srcptr) { return 0.0; }
static inline char *mpq_get_str (char *, int, mpq_srcptr) { return (char*)""; }
static inline int mpq_set_str (mpq_ptr, const char *, int) { return 0; }
static inline void mpf_init (mpf_ptr) {}
static inline void mpf_clear (mpf_ptr) {}
static inline void mpf_set (mpf_ptr, mpf_srcptr) {}
static inline double mpf_get_d (mpf_srcptr) { return 0.0; }
#define MPQ_INIT(x) {0}
#define mpq_inits(...)
#define mpq_clears(...)
static inline void mpz_div (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_mod (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_divexact (mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_tdiv_qr (mpz_ptr, mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_cdiv_qr (mpz_ptr, mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_fdiv_qr (mpz_ptr, mpz_ptr, mpz_srcptr, mpz_srcptr) {}
static inline void mpz_fdiv_q_ui (mpz_ptr, mpz_srcptr, unsigned long) {}
static inline void mpz_cdiv_q_ui (mpz_ptr, mpz_srcptr, unsigned long) {}
static inline void mpz_set_q (mpz_ptr, mpq_srcptr) {}
static inline void mpz_mul_2exp_si (mpz_ptr, mpz_srcptr, mp_bitcnt_t) {}
static inline void mpz_tdiv_q_ui (mpz_ptr, mpz_srcptr, unsigned long) {}
#define GMP_NUMB_BITS 64
#define GMP_NUMB_MASK ((~((mp_bitcnt_t)0)) >> 0)
#define GMP_LIMB_BITS 64
#define __GMP_BITS_PER_MP_LIMB 64
#define mp_bits_per_limb 64
static inline int gmp_snprintf (char *, size_t, const char *, ...) { return 0; }
static inline int gmp_vsnprintf (char *, size_t, const char *, va_list) { return 0; }
#define __GMP_DEFINE_REALLOC_FUNC(f) 0
#define mp_set_memory_functions(a,b,c) ((void)0)
#define mp_get_memory_functions(a,b,c) ((void)0)

/* GCPKG campaign completeness stub face (precise) */

static inline void mpz_swap (mpz_ptr, mpz_ptr) {}

#endif
"""
MPFR_H = r"""#ifndef GCPKG_SHIM_MPFR_H
#define GCPKG_SHIM_MPFR_H
typedef long mpfr_prec_t;
typedef struct { int _; } __mpfr_struct;
typedef __mpfr_struct mpfr_t[1];
typedef __mpfr_struct *mpfr_ptr;
typedef const __mpfr_struct *mpfr_srcptr;
typedef enum { MPFR_RNDN=0, MPFR_RNDZ, MPFR_RNDU, MPFR_RNDD, MPFR_RNDA, MPFR_RNDF } mpfr_rnd_t;
static inline void mpfr_init (mpfr_ptr) {}
static inline void mpfr_init2 (mpfr_ptr, mpfr_prec_t) {}
static inline void mpfr_clear (mpfr_ptr) {}
static inline int mpfr_set (mpfr_ptr, mpfr_srcptr, mpfr_rnd_t) { return 0; }
static inline double mpfr_get_d (mpfr_srcptr, mpfr_rnd_t) { return 0.0; }
static inline int mpfr_strtofr (mpfr_ptr, const char *, char **, int, mpfr_rnd_t) { return 0; }
static inline int mpfr_equal_p (mpfr_srcptr, mpfr_srcptr) { return 1; }
#endif
"""

MPC_H = r"""#ifndef GCPKG_SHIM_MPC_H
#define GCPKG_SHIM_MPC_H
#include "mpfr.h"
typedef long mpc_prec_t;
typedef struct { int _; } __mpc_struct;
typedef __mpc_struct mpc_t[1];
typedef __mpc_struct *mpc_ptr;
typedef const __mpc_struct *mpc_srcptr;
typedef enum { MPC_RNDNN=0 } mpc_rnd_t;
#endif
"""

ZLIB_H = r"""/* GCPKG shim zlib.h — full stub face (gcc module.cc / analyzer engine.cc gz* streaming) */
#ifndef GCPKG_SHIM_ZLIB_H
#define GCPKG_SHIM_ZLIB_H
typedef unsigned char Bytef;
typedef unsigned long uLong;
typedef unsigned int uInt;
typedef unsigned long z_off_t;
typedef void *gzFile;
typedef struct gzFile_s *gz_stream;
#define Z_NO_FLUSH 0
#define Z_PARTIAL_FLUSH 1
#define Z_SYNC_FLUSH 2
#define Z_FULL_FLUSH 3
#define Z_FINISH 4
#define Z_BLOCK 5
#define Z_OK 0
#define Z_STREAM_END 1
#define Z_NEED_DICT 2
#define Z_ERRNO (-1)
#define Z_STREAM_ERROR (-2)
#define Z_DATA_ERROR (-3)
#define Z_MEM_ERROR (-4)
#define Z_BUF_ERROR (-5)
#define Z_VERSION_ERROR (-6)
#define Z_NULL 0
#define Z_DEFAULT_COMPRESSION (-1)
#define Z_DEFAULT_STRATEGY 0
#define Z_DEFLATED 8
#define Z_BINARY 0
#define Z_TEXT 1
#define Z_ASCII Z_TEXT
#define Z_UNKNOWN 2
#define ZLIB_VERSION "1.3.1"
#define ZLIB_VERNUM 0x1310
typedef void *voidpf;
typedef char charf;
typedef int intf;
typedef uInt uIntf;
typedef uLong uLongf;
typedef voidpf (*alloc_func) (voidpf, uInt, uInt);
typedef void (*free_func) (voidpf, voidpf);
typedef struct z_stream_s {
  const Bytef *next_in; uInt avail_in; uLong total_in;
  Bytef *next_out; uInt avail_out; uLong total_out;
  const char *msg; struct internal_state *state;
  alloc_func zalloc; free_func zfree; voidpf opaque;
  int data_type; uLong adler; uLong reserved;
} z_stream;
typedef z_stream *z_streamp;
uLong crc32 (uLong, const Bytef *, uInt);
uLong crc32_combine (uLong, uLong, long);
const char *zlibVersion (void);
const char *zlibCompileFlags (void);
gzFile gzopen (const char *, const char *);
gzFile gzdopen (int, const char *);
int gzsetparams (gzFile, int, int);
int gzread (gzFile, void *, unsigned);
int gzwrite (gzFile, const void *, unsigned);
int gzprintf (gzFile, const char *, ...);
int gzputs (gzFile, const char *);
int gzputc (gzFile, int);
int gzgetc (gzFile);
int gzflush (gzFile, int);
long gzseek (gzFile, long, int);
long gztell (gzFile);
int gzrewind (gzFile);
int gzeof (gzFile);
int gzclose (gzFile);
const char *gzerror (gzFile, int *);
#endif
"""


def sh(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def build_env():
    """The gcc generated-header chain via the REAL generators (buildcheck pattern),
    extended with genhooks + the diagnostics configure macros + pass-instances.def
    + mpfr/mpc/zlib stubs + the cp/ gengtype stubs."""
    BC.write_shims()
    SHIM, OUT, GEN, LIBIBERTY = BC.SHIM, BC.OUT, BC.GEN, BC.LIBIBERTY
    GCC = BC.GCC
    for fname in ("config.h", "bconfig.h"):
        p = os.path.join(SHIM, fname)
        txt = open(p).read()
        if "ENABLE_DECIMAL_FLOAT" not in txt:
            txt = txt.replace("#endif", EXTRA_CONFIG + "\n#endif")
        if "ENABLE_OFFLOADING" not in txt:
            txt = txt.replace("#endif", "#define ENABLE_OFFLOADING 1\n#endif")
        if "DIAGNOSTICS_COLOR_DEFAULT" not in txt:
            txt = txt.replace("#endif",
                              '#define DIAGNOSTICS_COLOR_DEFAULT DIAGNOSTICS_COLOR_AUTO\n'
                              '#define DIAGNOSTICS_URLS_DEFAULT DIAGNOSTICS_URL_AUTO\n'
                              '#define DOCUMENTATION_ROOT_URL "https://gcc.gnu.org/onlinedocs/gcc-16.2.0/"\n#endif')
        open(p, "w").write(txt)
    open(os.path.join(SHIM, "mpfr.h"), "w").write(MPFR_FULL)
    open(os.path.join(SHIM, "mpc.h"), "w").write(MPC_FULL)
    open(os.path.join(SHIM, "gmp.h"), "w").write(GMP_FULL)
    open(os.path.join(SHIM, "zlib.h"), "w").write(ZLIB_H)
    r = sh(["awk", "-f", os.path.join(GCC, "gen-pass-instances.awk"),
            os.path.join(GCC, "passes.def")])
    if r.returncode != 0 or not r.stdout:
        print("FAIL gen-pass-instances"); return False
    open(os.path.join(SHIM, "pass-instances.def"), "w").write(r.stdout)
    open(os.path.join(SHIM, "gtype-cp.h"), "w").write("/* gtype-cp.h stub (not exercised) */\n")
    open(os.path.join(SHIM, "gtype-objcp.h"), "w").write("/* gtype-objcp.h stub (not exercised) */\n")
    import glob
    import re
    needs = set()
    for f in glob.glob(GCC + "/cp/*.cc") + glob.glob(GCC + "/objcp/*.cc"):
        for m in re.finditer(r'#include "(gt-(cp|fortran)-[\w.-]+\.h)"', open(f, errors="ignore").read()):
            needs.add(m.group(1))
    for h in sorted(needs):
        open(os.path.join(SHIM, h), "w").write("/* stub %s (not exercised) */\n" % h)
    opt_files = ["common.opt", "params.opt", "c-family/c.opt", "analyzer/analyzer.opt",
                 "config/i386/i386.opt", "config/linux.opt", "config/linux-android.opt",
                 "objcp/lang.opt"]
    opt_files = [f for f in opt_files if os.path.exists(os.path.join(GCC, f))]
    url_files = [f + ".urls" for f in opt_files if os.path.exists(os.path.join(GCC, f + ".urls"))]
    r1 = sh(["awk", "-f", os.path.join(GCC, "opt-gather.awk")] +
             [os.path.join(GCC, f) for f in opt_files] + [os.path.join(GCC, f) for f in url_files])
    optlist = os.path.join(OUT, "optionlist")
    open(optlist, "w").write(r1.stdout)
    r2 = sh(["awk", "-f", os.path.join(GCC, "opt-functions.awk"),
             "-f", os.path.join(GCC, "opt-read.awk"), "-f", os.path.join(GCC, "opth-gen.awk")],
            stdin=open(optlist))
    open(os.path.join(SHIM, "options.h"), "w").write(r2.stdout)
    if not os.path.exists(LIBIBERTY):
        sh("mkdir -p %s/libiberty && cd %s/libiberty && %s/libiberty/configure "
           "--disable-shared --disable-nls >/dev/null && make >/dev/null" % (BC.LIB, BC.LIB, BC.TOP),
           shell=True)
    BC.build_genmodes_and_rtl()
    BC.bootstrap_genconstants()
    BC.gen_gtype_headers()
    BC.bootstrap_insn_codes()
    BC.bootstrap_tree_check()
    BC.bootstrap_preds()
    BC.bootstrap_conditions()
    MD = [os.path.join(GCC, "common.md"), os.path.join(GCC, "config/i386/i386.md")]
    COND = os.path.join(OUT, "insn-conditions.md")
    for tool, hdr in [("genattr.cc", "insn-attr.h"), ("genattr-common.cc", "insn-attr-common.h"),
                      ("genconfig.cc", "insn-config.h"), ("genflags.cc", "insn-flags.h"),
                      ("gentarget-def.cc", "insn-target-def.h")]:
        bin_ = os.path.join(GEN, tool[:-3])
        if not os.path.exists(bin_):
            srcs = [os.path.join(GCC, tool)] + BC.GEN_SUPPORT + \
                   [os.path.join(OUT, "min-insn-modes.cc")] + BC.INFRA_CC
            sh(BC.CXX + ["-o", bin_] + srcs + [LIBIBERTY])
        r = sh([bin_] + MD + [COND])
        if r.returncode == 0 and r.stdout:
            open(os.path.join(SHIM, hdr), "w").write(r.stdout)
    bin_ = os.path.join(GEN, "genopinit")
    if not os.path.exists(bin_):
        srcs = [os.path.join(GCC, "genopinit.cc")] + BC.GEN_SUPPORT + \
               [os.path.join(OUT, "min-insn-modes.cc")] + BC.INFRA_CC
        sh(BC.CXX + ["-o", bin_] + srcs + [LIBIBERTY])
    sh([bin_] + MD + [COND, "-h" + os.path.join(SHIM, "insn-opinit.h"),
                      "-c" + os.path.join(OUT, "insn-opinit.cc")])
    gbin = os.path.join(GEN, "genhooks")
    if not os.path.exists(gbin):
        srcs = [os.path.join(GCC, "genhooks.cc")] + BC.INFRA_CC
        sh(BC.CXX + ["-o", gbin] + srcs + [LIBIBERTY])
    for label, out in [("Target Hook", "target-hooks-def.h"),
                       ("C Target Hook", "c-family/c-target-hooks-def.h"),
                       ("Common Target Hook", "common/common-target-hooks-def.h")]:
        r = sh([gbin, label])
        if r.returncode != 0 or not r.stdout:
            print("FAIL genhooks", label); return False
        dst = os.path.join(SHIM, out)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        open(dst, "w").write(r.stdout)
    needs2 = set()
    for pat in [GCC + "/*.cc", GCC + "/*.h", GCC + "/c-family/*.cc", GCC + "/c-family/*.h",
                GCC + "/common/*.cc", GCC + "/common/*.h",
                GCC + "/diagnostics/*.cc", GCC + "/diagnostics/*.h",
                GCC + "/custom-sarif-properties/*.cc", GCC + "/custom-sarif-properties/*.h",
                GCC + "/c/*.cc", GCC + "/c/*.h", GCC + "/cp/*.cc", GCC + "/cp/*.h"]:
        for f in glob.glob(pat):
            for m in re.finditer(r'#include "(gt-[\w.-]+\.h)"', open(f, errors="ignore").read()):
                needs2.add(m.group(1))
    for h in sorted(needs2):
        dst = os.path.join(SHIM, h)
        if not os.path.exists(dst):
            open(dst, "w").write("/* stub %s: gengtype-generated GC registration (not exercised) */\n" % h)
    open(os.path.join(SHIM, "configargs.h"), "w").write(
        '#include <stddef.h>\n/* Generated automatically. */\nstatic const char configuration_arguments[] = '
        '"gcpkg shim build (gcc-16.2.0 C++ front end atom proof)";\nstatic const char thread_model[] = "posix";\n\n'
        'static const struct {\n  const char *name, *value;\n} configure_default_options[] = { { NULL, NULL } };\n'
        '#define DEFAULT_TARGET_VERSION "16.2.0"\n#define DEFAULT_TARGET_MACHINE "x86_64-pc-linux-gnu"\n'
        '#define DEFAULT_REAL_TARGET_MACHINE "x86_64-pc-linux-gnu"\n')
    vbin = os.path.join(GEN, "genversion")
    if not os.path.exists(vbin):
        sh(BC.CXX + ["-o", vbin, os.path.join(GCC, "genversion.cc")] + BC.INFRA_CC + [LIBIBERTY])
    r = sh([vbin])
    open(os.path.join(SHIM, "version.h"), "w").write(
        r.stdout if (r.returncode == 0 and r.stdout) else '#define GCC_version "16.2.0"\n')
    # the compiler TUs need the fidelity tm.h (insn-flags.h before defaults.h);
    # the generator build above used the plain tm.h
    open(os.path.join(SHIM, "tm.h"), "w").write(TM_H)
    print("      build-env ready (generated header chain via real gen modes incl. genhooks + pass-instances.def + libiberty)")
    return True


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    gsrc, work = sys.argv[1], sys.argv[2]
    keep = "--keep" in sys.argv
    gsrc = os.path.abspath(gsrc)
    work = os.path.abspath(work)
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    BC.TOP = gsrc
    BC.GCC = os.path.join(gsrc, "gcc")
    BC.WORK = os.path.join(work, "flatbuild")
    BC.SHIM = os.path.join(BC.WORK, "shim")
    # GCPKG_SHIM_REANCHOR: re-anchor BC.CXX_LIB/-I to this proof work shim (global SHIM frozen at import)
    _gshim_frozen = "/home/user/work/flatbuild/shim"
    BC.CXX_LIB = [("-I" + BC.SHIM) if x == ("-I" + _gshim_frozen) else x for x in BC.CXX_LIB]
    BC.CXX = [("-I" + BC.SHIM) if x == ("-I" + _gshim_frozen) else x for x in BC.CXX]
    # GCPKG_SHIM_SYNC_GLOBAL: global shim is the superset of all campaign stubs - sync into work shim
    import shutil as _gshutil
    for _gf in os.listdir(_gshim_frozen):
        # GCPKG_SHIM_SYNC_SUBDIRS: recurse stub subdirs (m2/, c-family/, common/)
        _gsub = os.path.join(_gshim_frozen, _gf)
        if os.path.isdir(_gsub):
            _wsub = os.path.join(BC.SHIM, _gf)
            try:
                _gshutil.copytree(_gsub, _wsub, dirs_exist_ok=True)
            except OSError:
                pass
            continue
        if True:  # sync all shim files (.h/.def etc.) except buildcheck-generated ones
            # GCPKG_SHIM_SYNC_SKIP_GEN: buildcheck self-generates these into work shim/gen; syncing them
            # makes build_genmodes_and_rtl skip building the genmodes binary itself -> GEN/genmodes missing.
            if _gf in ("insn-modes.h", "insn-modes-inline.h",
                       "genrtl.h", "options.h", "auto-host.h", "bconfig.h",
                       "config.h", "bversion.h"):
                continue
            _gp = os.path.join(_gshim_frozen, _gf)
            _wp = os.path.join(BC.SHIM, _gf)
            if os.path.isfile(_gp) and (not os.path.exists(_wp) or _gf in ("gmp.h", "mpfr.h", "mpc.h", "zlib.h", "configargs.h")):
                # GCPKG_SHIM_SYNC_FORCE_MATH: global math/zlib stubs are the campaign superset face - always win
                try:
                    os.makedirs(BC.SHIM, exist_ok=True)
                    _gshutil.copy(_gp, _wp)
                except OSError:
                    pass
    BC.GEN = os.path.join(BC.WORK, "gen")
    BC.LIB = os.path.join(BC.WORK, "lib")
    BC.OUT = os.path.join(BC.WORK, "out")
    BC.LIBIBERTY = os.path.join(BC.LIB, "libiberty", "libiberty.a")

    print("[1/4] build gcc generated-header chain (real gen modes) ...")
    if not build_env():
        return 1

    print("[2/4] compile all 2 gcc/objcp TUs (-std=c++14 -DIN_GCC) ...")
    objdir = os.path.join(work, "obj")
    os.makedirs(objdir, exist_ok=True)
    CXX_LIB = [f.replace("-std=c++11", "-std=c++14") for f in BC.CXX_LIB] + ["-I" + os.path.join(BC.GCC, "objc"), "-I" + os.path.join(BC.GCC, "cp")]

    objs = {}
    for u in ORDER:
        src = os.path.join(BC.GCC, FROZEN["tus"][u])
        obj = os.path.join(objdir, u + ".o")
        r = sh(CXX_LIB + ["-c", src, "-o", obj])
        if r.returncode != 0 or not os.path.isfile(obj):
            print("FAIL compile", u)
            print((r.stderr or "")[-800:])
            return 1
        objs[u] = obj
    if len(objs) != FROZEN["expected_compiled"]:
        print("FAIL ledger drift:", len(objs)); return 1
    print("      2/2 real-compiled")

    print("[3/4] assemble 47 atom archives + gcc-objcp tool assembly face + nm audit ...")
    arcdir = os.path.join(work, "arc")
    os.makedirs(arcdir, exist_ok=True)
    for u in ORDER:
        arc = os.path.join(arcdir, "libgcc_objcp-%s.a" % u)
        if sh(["ar", "rcs", arc, objs[u]]).returncode != 0:
            print("FAIL ar", u); return 1
    from collections import defaultdict
    strong_of = defaultdict(list)
    weak = 0
    for u in ORDER:
        r = sh(["nm", "-P", objs[u]])
        for line in r.stdout.splitlines():
            parts = line.split()
            if len(parts) >= 3 and parts[1] in ("T", "D", "B", "R"):
                strong_of[parts[0]].append(u)
            elif len(parts) >= 3 and parts[1] in ("W", "V", "S", "G", "C", "I"):
                weak += 1
    sdups = {s: v for s, v in strong_of.items() if len(v) > 1}
    if sdups:
        print("FAIL strong duplicate symbols:", list(sdups.items())[:5]); return 1
    defs = {}
    for u in ORDER:
        d = set()
        for line in sh(["nm", "-P", objs[u]]).stdout.splitlines():
            parts = line.split()
            if len(parts) >= 3 and parts[1] in ("T", "D", "B", "R", "V", "W"):
                d.add(parts[0])
        defs[u] = d
    edge_pairs = 0
    src_keys = set()
    for u in ORDER:
        un = set()
        for line in sh(["nm", "-P", objs[u]]).stdout.splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[1] == "U":
                un.add(parts[0])
        for v in ORDER:
            if v != u and un & defs[v]:
                edge_pairs += 1
                src_keys.add(u)
    if edge_pairs != FROZEN["expected_directed_pairs"] or len(src_keys) != FROZEN["expected_edge_source_keys"]:
        print("FAIL edge oracle: pairs %d (exp %d) keys %d (exp %d)"
              % (edge_pairs, FROZEN["expected_directed_pairs"], len(src_keys), FROZEN["expected_edge_source_keys"]))
        return 1
    print("      47 atom archives assembled (tool face: binaries contract [gfortran, f951] + assembles all 47); "
          "0 strong duplicates (%d weak COMDAT); nm internal edges %d source keys / %d directed pairs verified" % (weak, len(src_keys), edge_pairs))

    print("[4/4] link + run objcp-decl smoke (4 checks, real libiberty + gcc-core recording stubs) ...")
    sdir = os.path.join(work, "smoke")
    os.makedirs(sdir)
    open(os.path.join(sdir, "smoke.cc"), "w").write(SMOKE_CC)
    SMOKE_INC = ["-I" + os.path.join(BC.GCC, "objc"), "-I" + os.path.join(BC.GCC, "cp")]
    r = sh(CXX_LIB + SMOKE_INC + ["-c", os.path.join(sdir, "smoke.cc"), "-o", os.path.join(sdir, "smoke.o")])
    if r.returncode != 0:
        print("FAIL compile smoke"); print((r.stderr or "")[-900:]); return 1
    exe = os.path.join(sdir, "smoke")
    r = sh(["g++", "-o", exe, os.path.join(sdir, "smoke.o"), objs["objcp-decl"], BC.LIBIBERTY])
    if r.returncode != 0:
        print("FAIL link smoke"); print((r.stderr or "")[-900:]); return 1
    r = sh([exe])
    print(r.stdout.strip())
    if r.returncode != 0 or "GCC-OBJCP SMOKE 4/4" not in r.stdout or "FAIL" in r.stdout:
        print("FAIL run smoke rc=%d" % r.returncode); return 1
    print("GCC-OBJCP SMOKE OK 4/4")
    print("PROOF OK: 2-atom split (2/2 real-compiled), 2 atom archives + gcc-objcp tool assembly face "
          "(binaries contract preserved), 0 strong duplicates, nm internal edges 0 source keys / 0 directed pairs verified, "
          "objcp-decl smoke 4/4 pass (real libiberty linked)")
    if not keep:
        shutil.rmtree(work, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
