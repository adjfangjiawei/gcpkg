#!/usr/bin/env python3
"""gcc_flat_fix.py — assign the gcc/ flat-root files to G2/G5 atoms and extend
the gcc--gnu catalog (facts.yaml components + atom dirs).

Matching: explicit exact names, then prefixes, then a sibling pass (same stem),
then a LEFTOVERS table. No catch-all: unassigned files abort the run.

Usage: python3 gcc_flat_fix.py [--audit]     (from the repo root)
"""
import os
import sys

FAMILY = "ports/gcc--gnu"
SRC_URL = "https://codeload.github.com/gcc-mirror/gcc/tar.gz/refs/tags/releases/gcc-16.2.0"
SRC_SHA = "efcf9975b5714f6bb1c6dcbc083558aa389278ad9af5d92fc52d1097541ee4bc"
GCC = "/tmp/gccsrc/gcc-src/gcc"

# atom -> (description, [exact names], [prefixes])
MAP = [
("gcc-meta", "GCC source-tree meta files (change history, version stamps, licenses)",
 ["ABOUT-GCC-NLS","BASE-VER","COPYING","COPYING.LIB","COPYING3","COPYING3.LIB","DATESTAMP","DEV-PHASE",
  "FSFChangeLog","FSFChangeLog.10","FSFChangeLog.11","LANGUAGES","ONEWS","README.Portability","ChangeLog","ChangeLog.lib",
  "ChangeLog.jit","ChangeLog.tree-ssa","ChangeLog.dataflow","ChangeLog.gimple-classes","ChangeLog.graphite","ChangeLog.ptr","ChangeLog.tuples"] +
 ["ChangeLog-%d"%y for y in range(1997,2026)], []),
("gcc-build-infra", "GCC compiler build infrastructure (configure, Makefile, config fragments, multilib generator)",
 ["Makefile.in","acinclude.m4","aclocal.m4","config.in","configure","configure.ac","configure.tgt",
  "cstamp-h.in","exec-tool.in","lock-and-run.sh","mkconfig.sh","genmultilib"], []),
("gcc-gen-support", "Shared machine-description generator kernel (gensupport, read-md)",
 ["gensupport.cc","gensupport.h","read-md.cc","read-md.h","conditions.h"], []),
("gcc-genattr-common", "Insn attribute common generator (genattr-common)", ["genattr-common.cc","genattr-common.h"], []),
("gcc-gengtype", "GTY type description generator (gengtype)", [], ["gengtype"]),
("gcc-genmatch", "GIMPLE/RTL match-pattern generator (genmatch)",
 ["genmatch.cc","generic-match-head.cc","generic-match.h","match.pd"], []),
("gcc-genattr", "Insn attribute generator (genattr)", ["genattr.cc"], []),
("gcc-genattrtab", "Insn attribute table generator (genattrtab)", ["genattrtab.cc"], []),
("gcc-genautomata", "Insn automata scheduler-model generator (genautomata)", ["genautomata.cc"], []),
("gcc-gencfn-macros", "Builtins call-function macro generator (gencfn-macros)", ["gencfn-macros.cc"], []),
("gcc-gencheck", "IR checking generator (gencheck)", ["gencheck.cc"], []),
("gcc-genchecksum", "Source checksum generator (genchecksum)", ["genchecksum.cc"], []),
("gcc-gencodes", "Insn code enum generator (gencodes)", ["gencodes.cc"], []),
("gcc-genconditions", "Machine condition generator (genconditions)", ["genconditions.cc"], []),
("gcc-genconfig", "Insn config generator (genconfig)", ["genconfig.cc"], []),
("gcc-genconstants", "Machine constant generator (genconstants)", ["genconstants.cc"], []),
("gcc-genemit", "Insn emitter generator (genemit)", ["genemit.cc"], []),
("gcc-genenums", "Machine mode enum generator (genenums)", ["genenums.cc"], []),
("gcc-genextract", "Insn extractor generator (genextract)", ["genextract.cc"], []),
("gcc-genflags", "Insn flag generator (genflags)", ["genflags.cc"], []),
("gcc-gengenrtl", "RTL generator constructor builder (gengenrtl)", ["gengenrtl.cc"], []),
("gcc-genhooks", "Target hook generator (genhooks)", ["genhooks.cc"], []),
("gcc-genmddeps", "Machine-description dependency generator (genmddeps)", ["genmddeps.cc"], []),
("gcc-genmddump", "Machine-description dumper (genmddump)", ["genmddump.cc"], []),
("gcc-genmodes", "Machine mode generator (genmodes)", ["genmodes.cc"], []),
("gcc-genopinit", "Insn operator-init generator (genopinit)", ["genopinit.cc"], []),
("gcc-genoutput", "Insn output template generator (genoutput)", ["genoutput.cc"], []),
("gcc-genpeep", "Peephole generator (genpeep)", ["genpeep.cc"], []),
("gcc-genpreds", "Insn predicate generator (genpreds)", ["genpreds.cc"], []),
("gcc-genrecog", "Insn recognizer generator (genrecog)", ["genrecog.cc"], []),
("gcc-gentarget-def", "Target definition generator (gentarget-def)", ["gentarget-def.cc"], []),
("gcc-genversion", "Version header generator (genversion)", ["genversion.cc"], []),
("gcc-gen-pass-instances", "Pass instance table generator (gen-pass-instances.awk)", ["gen-pass-instances.awk"], []),
("gcc-options", "Compiler options machinery (opts engine, option definitions & awk generators)",
 ["common.opt","params.opt","common.md","opts.cc","opts.h","opts-common.cc","opts-common.h","opts-global.cc",
  "opts-diagnostic.cc","opt-problem.cc","opt-problem.h","opt-suggestions.cc","opt-suggestions.h","optinfo.cc",
  "optinfo.h","optinfo-emit-json.cc","opt-functions.awk","opt-gather.awk","opt-include.awk","opt-read.awk",
  "optc-gen.awk","optc-save-gen.awk","opth-gen.awk","options-urls-cc-gen.awk",
  "regenerate-attr-urls.py","regenerate-opt-urls.py","gdbhooks.py","gdbasan.in","gdbinit.in",
  "common.opt.urls","params.opt.urls","opts-jobserver.h"], []),
("gcc-driver", "GCC compiler driver (gcc.cc, gcc-ar, argv handling)",
 ["gcc.cc","gcc-ar.cc","gcc-main.cc","gcc.h","unique-argv.h"], []),
("gcc-toplev", "Compiler top level & main entry (toplev)",
 ["toplev.cc","toplev.h","main.cc"], []),
("gcc-collect2", "collect2 linker wrapper & AIX glue",
 ["collect2.cc","collect2.h","collect2-aix.cc","collect2-aix.h","collect-utils.cc","collect-utils.h"], []),
("gcc-tree-ir", "Tree IR core (tree nodes, iterators, SSA names, conversions, printers)",
 ["tree.cc","tree.h","tree-core.h","tree.def","treestruct.def","tree-ssanames.cc","tree-ssanames.h",
  "convert.cc","convert.h","tree-ssa-operands.cc","tree-ssa-operands.h","print-tree.cc","print-tree.h",
  "tree-pretty-print.cc","tree-pretty-print.h","tree-pretty-print-markup.h","tree-iterator.cc","tree-iterator.h",
  "is-a.h","iterator-utils.h","typeclass.h","tree-hash-traits.h","tree-hasher.h"], []),
("gcc-gimple-ir", "GIMPLE IR core (statements, iterators, builder, walker, pretty-printer, folding)",
 ["gimple.cc","gimple.h","gimple.def","gsstruct.def","gimple-iterator.cc","gimple-iterator.h",
  "gimple-builder.cc","gimple-builder.h","gimple-expr.cc","gimple-expr.h","gimple-walk.cc","gimple-walk.h",
  "gimple-pretty-print.cc","gimple-pretty-print.h","gimple-fold.cc","gimple-fold.h","gimple-match-head.cc",
  "gimple-match-exports.cc","gimple-match.h","gimple-predict.h"], []),
("gcc-gimplify", "GIMPLE lowering (gimplifier)",
 ["gimplify.cc","gimplify.h","gimplify-me.cc","gimplify-me.h","gimplify_reg_info.h","gimple-low.cc","gimple-low.h"], []),
("gcc-fold", "Tree constant folding (fold-const)",
 ["fold-const.cc","fold-const.h","fold-const-call.cc","fold-const-call.h","fold-mem-offsets.cc","fold-mem-offsets.h"], []),
("gcc-ssa", "SSA construction & destruction, CFG/eh, dominance, tree-DFA, TER, coalescing",
 ["tree-ssa.cc","tree-ssa.h","tree-into-ssa.cc","tree-into-ssa.h","tree-outof-ssa.cc","tree-outof-ssa.h",
  "dominance.cc","dominance.h","domwalk.cc","domwalk.h","tree-cfg.cc","tree-cfg.h","tree-cfgcleanup.cc",
  "tree-cfgcleanup.h","tree-eh.cc","tree-eh.h","tree-phinodes.cc","tree-phinodes.h","tree-nrv.cc",
  "tree-tailcall.cc","tree-inline.cc","tree-inline.h","tree-nested.cc","tree-nested.h",
  "tree-ssa-live.cc","tree-ssa-live.h","tree-ssa-threadupdate.cc","tree-ssa-threadupdate.h",
  "tree-dfa.cc","tree-dfa.h","tree-ssa-ter.cc","tree-ssa-ter.h","tree-ssa-coalesce.cc","tree-ssa-coalesce.h","gimple-ssa.h",
  "tree-ssa-address.cc","tree-ssa-address.h","ssa.h","ssa-iterators.h","tree-affine.cc","tree-affine.h"], []),
("gcc-pass-ccp", "SSA conditional constant propagation (tree-ssa-ccp)",
 ["tree-ssa-ccp.cc","tree-ssa-ccp.h"], []),
("gcc-pass-dse", "Store elimination, GIMPLE & RTL (tree-ssa-dse, dse)",
 ["tree-ssa-dse.cc","tree-ssa-dse.h","dse.cc","dse.h"], []),
("gcc-pass-dce", "Dead code elimination (dce, ext-dce, tree-ssa-dce)",
 ["dce.cc","dce.h","ext-dce.cc","ext-dce.h","tree-ssa-dce.cc","tree-ssa-dce.h"], []),
("gcc-pass-sink", "SSA store sinking (tree-ssa-sink)", ["tree-ssa-sink.cc"], []),
("gcc-pass-forwprop", "SSA forward propagation (tree-ssa-forwprop)", ["tree-ssa-forwprop.cc"], []),
("gcc-pass-fwprop", "RTL forward propagation (fwprop)", ["fwprop.cc"], []),
("gcc-pass-phiopt", "SSA phi optimization (phiopt, phiprop)",
 ["tree-ssa-phiopt.cc","tree-ssa-phiprop.cc"], []),
("gcc-pass-pre", "SSA partial redundancy elimination (tree-ssa-pre)", ["tree-ssa-pre.cc"], []),
("gcc-pass-reassoc", "SSA reassociation (tree-ssa-reassoc)",
 ["tree-ssa-reassoc.cc","tree-ssa-reassoc.h"], []),
("gcc-pass-sccvn", "SSA value numbering (sccvn, scopedtables)",
 ["tree-ssa-sccvn.cc","tree-ssa-sccvn.h","tree-ssa-scopedtables.cc","tree-ssa-scopedtables.h"], []),
("gcc-pass-tailmerge", "SSA tail merging (tree-ssa-tail-merge)", ["tree-ssa-tail-merge.cc"], []),
("gcc-pass-threadjump", "SSA jump threading (threadedge, threadbackward)",
 ["tree-ssa-threadedge.cc","tree-ssa-threadedge.h","tree-ssa-threadbackward.cc"], []),
("gcc-pass-uninit", "SSA uninitialized read detection (tree-ssa-uninit)", ["tree-ssa-uninit.cc"], []),
("gcc-pass-strlen", "SSA string length optimization (tree-ssa-strlen)",
 ["tree-ssa-strlen.cc","tree-ssa-strlen.h"], []),
("gcc-pass-alias", "SSA alias analysis (tree-ssa-alias)",
 ["tree-ssa-alias.cc","tree-ssa-alias.h","tree-ssa-alias-compare.h"], []),
("gcc-pass-pta", "Points-to analysis (structalias, Andersen, pointer-query, constraints)",
 ["tree-ssa-structalias.cc","tree-ssa-structalias.h","pta-andersen.cc","pta-andersen.h",
  "pointer-query.cc","pointer-query.h","gimple-ssa-pta-constraints.cc","gimple-ssa-pta-constraints.h"], []),
("gcc-pass-math-opts", "SSA math optimizations (math-opts, ccmp)",
 ["tree-ssa-math-opts.cc","tree-ssa-math-opts.h","ccmp.cc","ccmp.h"], []),
("gcc-pass-store-merging", "SSA store merging (tree-ssa-store-merging, gimple-ssa-store-merging)",
 ["tree-ssa-store-merging.cc","gimple-ssa-store-merging.cc"], []),
("gcc-pass-strength-reduction", "SSA strength reduction (tree-ssa-strength-reduction, gimple-ssa-strength-reduction)",
 ["tree-ssa-strength-reduction.cc","gimple-ssa-strength-reduction.cc"], []),
("gcc-pass-warn", "SSA warning passes (access/alloca/restrict/sprintf/nonnull/recursion/predicates)",
 ["tree-ssa-warn-access.cc","tree-ssa-warn-access.h","gimple-ssa-warn-access.cc",
  "tree-ssa-warn-alloca.cc","gimple-ssa-warn-alloca.cc",
  "tree-ssa-warn-restrict.cc","tree-ssa-warn-restrict.h","gimple-ssa-warn-restrict.cc",
  "tree-ssa-sprintf.cc","gimple-ssa-sprintf.cc","tree-ssa-nonnull-compare.cc","gimple-ssa-nonnull-compare.cc",
  "gimple-warn-recursion.cc","gimple-predicate-analysis.cc","gimple-predicate-analysis.h"], []),
("gcc-pass-paths", "SSA path isolation, splitting & switch conversion",
 ["tree-ssa-isolate-paths.cc","gimple-ssa-isolate-paths.cc","tree-ssa-split-paths.cc","gimple-ssa-split-paths.cc",
  "tree-ssa-ifcombine.cc","tree-switch-conversion.cc","tree-switch-conversion.h","gimple-if-to-switch.cc"], []),
("gcc-pass-propagate", "SSA propagation & copy propagation (propagate, uncprop, backprop, sccopy, copy)",
 ["tree-ssa-propagate.cc","tree-ssa-propagate.h","tree-ssa-uncprop.cc","gimple-ssa-uncprop.cc",
  "tree-ssa-backprop.cc","gimple-ssa-backprop.cc","tree-ssa-sccopy.cc","gimple-ssa-sccopy.cc",
  "tree-ssa-copy.cc"], []),
("gcc-pass-crc", "CRC verification optimization (crc-verification, gimple-crc)",
 ["crc-verification.cc","crc-verification.h","gimple-crc-optimization.cc"], []),
("gcc-pass-hardening", "Control-flow & condition hardening passes",
 ["gimple-harden-conditionals.cc","gimple-harden-control-flow.cc"], []),
("gcc-pass-bitint", "Bit-integer lowering (lower-bitint, laddress)",
 ["gimple-lower-bitint.cc","gimple-lower-bitint.h","gimple-laddress.cc"], []),
("gcc-pass-array-bounds", "Array bounds checking pass (gimple-array-bounds)",
 ["gimple-array-bounds.cc","gimple-array-bounds.h"], []),
("gcc-pass-isel", "GIMPLE instruction selection (gimple-isel)", ["gimple-isel.cc"], []),
("gcc-pass-stdarg", "stdarg optimization (tree-stdarg)", ["tree-stdarg.cc","tree-stdarg.h"], []),
("gcc-pass-coroutine", "Coroutine lowering (coroutine-passes)", ["coroutine-passes.cc"], []),
("gcc-pass-assume", "Assume/UB hint handling (tree-assume)", ["tree-assume.cc"], []),
("gcc-pass-call-cdce", "Conditional dead call elimination (tree-call-cdce)", ["tree-call-cdce.cc"], []),
("gcc-pass-emutls", "Emulated TLS expansion (tree-emutls)", ["tree-emutls.cc"], []),
("gcc-pass-dom", "DOM optimizer (tree-ssa-dom)", ["tree-ssa-dom.cc","tree-ssa-dom.h"], []),
("gcc-pass-value-prof", "Value profiling (value-prof)", ["value-prof.cc","value-prof.h"], []),
("gcc-pass-tracer", "Tracer path duplication (tracer)", ["tracer.cc","tracer.h"], []),
("gcc-pass-trans-mem", "Transactional memory expansion (trans-mem)", ["trans-mem.cc","trans-mem.h"], []),
("gcc-pass-parloops", "Loop parallelization (tree-parloops)",
 ["tree-parloops.cc","tree-parloops.h"], []),
("gcc-loop-optimizer", "Loop optimizer family (loop-*, tree-ssa-loop-*, tree-loop-*, gimple-loop-*, scev, datarefs, predcom, if-conv, distribution)",
 ["loop-invariant.cc","loop-invariant.h","loop-init.cc","loop-init.h","loop-iv.cc","loop-iv.h",
  "loop-unroll.cc","loop-unroll.h","loop-doloop.cc","hw-doloop.cc","hw-doloop.h",
  "tree-ssa-loop.cc","tree-ssa-loop.h","tree-ssa-loop-ch.cc","tree-ssa-loop-im.cc","tree-ssa-loop-ivcanon.cc",
  "tree-ssa-loop-ivopts.cc","tree-ssa-loop-ivopts.h","tree-ssa-loop-manip.cc","tree-ssa-loop-manip.h",
  "tree-ssa-loop-niter.cc","tree-ssa-loop-niter.h","tree-ssa-loop-prefetch.cc","tree-ssa-loop-split.cc",
  "tree-ssa-loop-unswitch.cc","gimple-loop-interchange.cc","gimple-loop-jam.cc","gimple-loop-versioning.cc",
  "tree-chrec.cc","tree-chrec.h","tree-scalar-evolution.cc","tree-scalar-evolution.h",
  "tree-data-ref.cc","tree-data-ref.h","ddg.cc","ddg.h","dep-fusion.cc","dep-fusion.h",
  "tree-predcom.cc","tree-predcom.h","modulo-sched.cc","modulo-sched.h",
  "tree-if-conv.cc","tree-if-conv.h","tree-loop-distribution.cc"], []),
("gcc-tree-vect", "Auto-vectorizer family (tree-vect-*, vector builders, perm indices)",
 ["tree-vect-data-refs.cc","tree-vect-generic.cc","tree-vect-loop-manip.cc","tree-vect-loop.cc",
  "tree-vect-patterns.cc","tree-vect-slp-patterns.cc","tree-vect-slp.cc","tree-vect-stmts.cc",
  "tree-vectorizer.cc","tree-vectorizer.h","tree-vector-builder.cc","tree-vector-builder.h",
  "vec-perm-indices.cc","vec-perm-indices.h","vector-builder.h","int-vector-builder.h","mux-utils.h"], []),
("gcc-vrp", "Value-range propagation & range engine (tree-vrp, vr-values, gimple-range*, range*, value-*)",
 ["tree-vrp.cc","tree-vrp.h","vr-values.cc","vr-values.h","gimple-range.cc","gimple-range.h",
  "gimple-range-cache.cc","gimple-range-cache.h","gimple-range-edge.cc","gimple-range-edge.h",
  "gimple-range-fold.cc","gimple-range-fold.h","gimple-range-gori.cc","gimple-range-gori.h",
  "gimple-range-infer.cc","gimple-range-infer.h","gimple-range-op.cc","gimple-range-op.h",
  "gimple-range-path.cc","gimple-range-path.h","gimple-range-phi.cc","gimple-range-phi.h",
  "gimple-range-tests.cc","gimple-range-trace.cc","gimple-range-trace.h",
  "range.cc","range.h","range-op.cc","range-op.h","range-op-float.cc","range-op-ptr.cc","range-op-mixed.h",
  "value-range.cc","value-range.h","value-range-pretty-print.cc","value-range-pretty-print.h",
  "value-range-storage.cc","value-range-storage.h","value-relation.cc","value-relation.h",
  "value-query.cc","value-query.h","value-pointer-equiv.cc","value-pointer-equiv.h"], []),
("gcc-pass-complex", "Complex operation lowering (tree-complex)", ["tree-complex.cc"], []),
("gcc-pass-object-size", "Object size tracking (tree-object-size)",
 ["tree-object-size.cc","tree-object-size.h"], []),
("gcc-pass-sra", "Scalar replacement of aggregates (tree-sra)", ["tree-sra.cc","tree-sra.h"], []),
("gcc-pass-vtable-verify", "Vtable verification (vtable-verify)",
 ["vtable-verify.cc","vtable-verify.h"], []),
("gcc-pass-sanitizers", "Sanitizer pass glue (asan, tsan, ubsan, lsan, hwasan, sancov, sanopt)",
 ["asan.cc","asan.h","tsan.cc","tsan.h","ubsan.cc","ubsan.h","lsan.cc","hwasan.cc","hwasan.h",
  "sancov.cc","sanopt.cc","sanopt.h","sanitizer.def"], []),
("gcc-pass-compare-elim", "Compare elimination (compare-elim)", ["compare-elim.cc"], []),
("gcc-pass-auto-inc-dec", "Auto increment/decrement pass (auto-inc-dec)", ["auto-inc-dec.cc"], []),
("gcc-pass-bb-reorder", "Basic block reordering (bb-reorder, prime-paths)",
 ["bb-reorder.cc","bb-reorder.h","prime-paths.cc","prime-paths.h"], []),
("gcc-pass-ifcvt", "If-conversion (ifcvt)", ["ifcvt.cc","ifcvt.h"], []),
("gcc-pass-jump", "Jump optimization (jump)", ["jump.cc","jump.h"], []),
("gcc-pass-mode-switching", "Mode switching (mode-switching, init-regs)",
 ["mode-switching.cc","init-regs.cc","init-regs.h"], []),
("gcc-pass-adjust-alignment", "Adjust alignment pass (adjust-alignment)", ["adjust-alignment.cc"], []),
("gcc-pass-multiple-targets", "Multiple target clones (multiple_target)", ["multiple_target.cc"], []),
("gcc-pass-pair-fusion", "Pair fusion & store-forward avoidance",
 ["pair-fusion.cc","pair-fusion.h","avoid-store-forwarding.cc","avoid-store-forwarding.h"], []),
("gcc-pass-mcf", "Min-cut filler (mcf)", ["mcf.cc"], []),
("gcc-pass-ree", "Redundant extension elimination (ree)", ["ree.cc"], []),
("gcc-pass-combine", "Insn combine & late combine (combine, cprop, stack-adj)",
 ["combine.cc","combine-stack-adj.cc","late-combine.cc","cprop.cc"], []),
("gcc-pass-reload", "Reload & register pressure (reload, reg-stack, reginfo, regstat)",
 ["reload.cc","reload.h","reload1.cc","reg-stack.cc","reg-stack.h","reginfo.cc","regstat.cc","regstat.h"], []),
("gcc-pass-regrename", "Register renaming & copy propagation (regrename, regcprop, caller-save)",
 ["regrename.cc","regrename.h","regcprop.cc","regcprop.h","caller-save.cc","caller-save.h"], []),
("gcc-pass-sched", "Instruction scheduling (sched, haifa, sel-sched, sreal)",
 ["sched-int.h","sched-rgn.cc","sched-ebb.cc","sched-deps.cc","sched-vis.cc","haifa-sched.cc",
  "sel-sched.cc","sel-sched.h","sel-sched-dump.cc","sel-sched-dump.h","sel-sched-ir.cc","sel-sched-ir.h",
  "sreal.cc","sreal.h"], []),
("gcc-pass-reorg", "Post-reorg optimization (reorg, resource)",
 ["reorg.cc","resource.cc","resource.h"], []),
("gcc-pass-postreload", "Post-reload passes (postreload, early-remat, web, lower-subreg)",
 ["postreload.cc","early-remat.cc","web.cc","lower-subreg.cc","lower-subreg.h"], []),
("gcc-pass-var-tracking", "Variable tracking (var-tracking, valtrack)",
 ["var-tracking.cc","valtrack.cc","valtrack.h"], []),
("gcc-pass-stack", "Stack frame handling (stack, shrink-wrap, ptr-mod)",
 ["stack.cc","stack.h","shrink-wrap.cc","shrink-wrap.h","stack-ptr-mod.cc"], []),
("gcc-pass-lcm", "Lazy code motion (lcm)", ["lcm.cc","lcm.h"], []),
("gcc-df", "Dataflow framework (df-*)", ["df-core.cc","df-problems.cc","df-scan.cc","df.h"], []),
("gcc-alloc-ira", "Integrated register allocator (ira)",
 ["ira.cc","ira.h","ira-int.h","ira-build.cc","ira-color.cc","ira-conflicts.cc","ira-costs.cc",
  "ira-emit.cc","ira-lives.cc"], []),
("gcc-alloc-lra", "Local register allocator (lra)",
 ["lra.cc","lra.h","lra-int.h","lra-assigns.cc","lra-coalesce.cc","lra-constraints.cc",
  "lra-eliminations.cc","lra-lives.cc","lra-remat.cc","lra-spills.cc"], []),
("gcc-lto-streamer", "LTO & tree/gimple streamers (lto-*, data-streamer*, *-streamer*)",
 ["lto-cgraph.cc","lto-compress.cc","lto-compress.h","lto-ltrans-cache.cc","lto-ltrans-cache.h",
  "lto-opts.cc","lto-section-in.cc","lto-section-out.cc","lto-section-names.h",
  "lto-streamer.cc","lto-streamer.h","lto-streamer-in.cc","lto-streamer-out.cc","lto-wrapper.cc",
  "data-streamer.cc","data-streamer.h","data-streamer-in.cc","data-streamer-out.cc","streamer-hooks.h",
  "streamer-hooks.cc","tree-streamer.cc","tree-streamer.h","tree-streamer-in.cc","tree-streamer-out.cc",
  "gimple-streamer-in.cc","gimple-streamer-out.cc","gimple-streamer.h"], []),
("gcc-builtins", "Builtins & internal functions (builtins, internal-fn, language builtins, memmodel)",
 ["builtins.cc","builtins.h","builtins.def","internal-fn.cc","internal-fn.h","internal-fn.def",
  "sync-builtins.def","coroutine-builtins.def","gtm-builtins.def","omp-builtins.def",
  "cppbuiltin.cc","cppbuiltin.h","memmodel.h"], []),
("gcc-optabs", "Optabs & libfuncs (optabs*)",
 ["optabs.cc","optabs.h","optabs.def","optabs-libfuncs.cc","optabs-libfuncs.h","optabs-query.cc",
  "optabs-query.h","optabs-tree.cc","optabs-tree.h","libfuncs.h"], []),
("gcc-expr", "Expression & statement expansion (expr, explow, expmed, dojump, calls, alias, stmt, asm-toplevel)",
 ["expr.cc","expr.h","explow.cc","explow.h","expmed.cc","expmed.h","dojump.cc","dojump.h",
  "calls.cc","calls.h","alias.cc","alias.h","stmt.cc","stmt.h","asm-toplevel.cc"], []),
("gcc-function", "Function representation & exceptions (function, function-abi, except)",
 ["function.cc","function.h","function-abi.cc","function-abi.h","except.cc","except.h","except.def"], []),
("gcc-predict", "Branch prediction (predict, profile-count)",
 ["predict.cc","predict.h","predict.def","profile-count.cc","profile-count.h","gimple-predict.h"], []),
("gcc-varasm", "Assembler output (varasm, final, xcoff, gsyms)",
 ["varasm.cc","varasm.h","final.cc","output.h","xcoff.h","gsyms.h"], []),
("gcc-dwarf2", "Debug output: DWARF/CTF/CodeView/VMS (dwarf2*, ctfc, ctfout, btfout, vmsdbgout, debug)",
 ["dwarf2asm.cc","dwarf2asm.h","dwarf2cfi.cc","dwarf2codeview.cc","dwarf2codeview.h","dwarf2ctf.cc",
  "dwarf2ctf.h","dwarf2out.cc","dwarf2out.h","ctfc.cc","ctfc.h","ctfout.cc","ctfout.h","btfout.cc",
  "btfout.h","vmsdbgout.cc","vmsdbg.h","debug.cc","debug.h"], []),
("gcc-coverage", "Coverage & profiling (gcov, coverage, profile, path-coverage, auto-profile)",
 ["gcov.cc","gcov.h","gcov-io.cc","gcov-io.h","gcov-tool.cc","gcov-dump.cc","coverage.cc","coverage.h",
  "profile.cc","profile.h","path-coverage.cc","auto-profile.cc","auto-profile.h",
  "hierarchical_discriminator.cc","hierarchical_discriminator.h","tree-profile.cc"], []),
("gcc-omp", "OpenMP/OpenACC lowering (omp-*)",
 ["omp-expand.cc","omp-expand.h","omp-general.cc","omp-general.h","omp-low.cc","omp-low.h",
  "omp-oacc-kernels-decompose.cc","omp-oacc-neuter-broadcast.cc","omp-offload.cc","omp-offload.h",
  "omp-simd-clone.cc","omp-simd-clone.h","omp-api.h","omp-selectors.h"], []),
("gcc-graphite", "Graphite polyhedral optimizer (graphite-*, sese)",
 ["graphite.cc","graphite.h","graphite-dependences.cc","graphite-isl-ast-to-gimple.cc",
  "graphite-optimize-isl.cc","graphite-poly.cc","graphite-poly.h","graphite-scop-detection.cc",
  "graphite-sese-to-poly.cc","sese.cc","sese.h"], []),
("gcc-ipa-core", "IPA framework (ipa core, refs, visibility, predicates, clones/thunks)",
 ["ipa.cc","ipa.h","ipa-utils.cc","ipa-utils.h","ipa-ref.cc","ipa-ref.h","ipa-reference.cc","ipa-reference.h",
  "ipa-comdats.cc","ipa-visibility.cc","ipa-free-lang-data.cc","ipa-polymorphic-call.cc","ipa-polymorphic-call.h",
  "ipa-predicate.cc","ipa-predicate.h","ipa-param-manipulation.cc","ipa-param-manipulation.h",
  "ipa-locality-cloning.cc","ipa-locality-cloning.h","symtab-clones.cc","symtab-clones.h",
  "symtab-thunks.cc","symtab-thunks.h","symbol-summary.h"], []),
("gcc-ipa-inline", "IPA inliner (ipa-inline, ipa-fnsummary)",
 ["ipa-inline.cc","ipa-inline.h","ipa-inline-analysis.cc","ipa-inline-transform.cc",
  "ipa-fnsummary.cc","ipa-fnsummary.h"], []),
("gcc-ipa-cp", "IPA constant propagation (ipa-cp)", ["ipa-cp.cc","ipa-cp.h"], []),
("gcc-ipa-sra", "IPA scalar replacement of aggregates (ipa-sra)", ["ipa-sra.cc"], []),
("gcc-ipa-icf", "IPA identical code folding (ipa-icf)",
 ["ipa-icf.cc","ipa-icf.h","ipa-icf-gimple.cc","ipa-icf-gimple.h"], []),
("gcc-ipa-modref", "IPA mod-ref analysis (ipa-modref)",
 ["ipa-modref.cc","ipa-modref.h","ipa-modref-tree.cc","ipa-modref-tree.h"], []),
("gcc-ipa-prop", "IPA property propagation & cloning (prop, split, profile)",
 ["ipa-prop.cc","ipa-prop.h","ipa-split.cc","ipa-profile.cc"], []),
("gcc-ipa-pure-const", "IPA pure/const analysis (ipa-pure-const)", ["ipa-pure-const.cc"], []),
("gcc-ipa-devirt", "IPA devirtualization (ipa-devirt)", ["ipa-devirt.cc","ipa-devirt.h"], []),
("gcc-ipa-strub", "IPA struct-by-reference transformation (ipa-strub)",
 ["ipa-strub.cc","ipa-strub.h"], []),
("gcc-cgraph", "Callgraph & symbol table (cgraph*, symtab*, varpool)",
 ["cgraph.cc","cgraph.h","cgraphbuild.cc","cgraphclones.cc","cgraphunit.cc","varpool.cc","varpool.h",
  "symtab.cc","symtab.h","gcc-symtab.h"], []),
("gcc-rtl-core", "RTL core (rtl, emit-rtl, recog, rtlanal, simplify-rtx, iterators, regs, hard-reg-set)",
 ["rtl.cc","rtl.h","rtl.def","emit-rtl.cc","emit-rtl.h","recog.cc","recog.h","rtlanal.cc","rtlanal.h",
  "simplify-rtx.cc","rtlhooks.cc","rtlhooks.h","rtlhooks-def.h","rtl-error.cc","rtl-error.h","rtlhash.cc",
  "rtlhash.h","print-rtl.cc","print-rtl.h","read-rtl.cc","read-rtl.h","insn-notes.def","reg-notes.def",
  "cfg-flags.def","rtl-tests.cc","rtl-iter.h","regs.h","regset.h","hard-reg-set.h","insn-addr.h",
  "addresses.h","lists.cc"], []),
("gcc-rtl-func", "RTL function representation (rtl-function, readers/printers)",
 ["rtl-function.cc","rtl-function.h","read-rtl-function.cc","read-rtl-function.h","print-rtl-function.cc"], []),
("gcc-rtl-cfg", "RTL & loop CFG manipulation (cfg*, cfgrtl, cfgloop*, basic-block)",
 ["cfg.cc","cfg.h","cfganal.cc","cfganal.h","cfgbuild.cc","cfgbuild.h","cfgcleanup.cc","cfgcleanup.h",
  "cfgexpand.cc","cfgexpand.h","cfghooks.cc","cfghooks.h","cfgloop.cc","cfgloop.h","cfgloopanal.cc",
  "cfgloopmanip.cc","cfgloopmanip.h","cfgrtl.cc","cfgrtl.h","basic-block.h","bbitmap.h"], []),
("gcc-pass-cse", "Common subexpression elimination (cse, cselib, gcse-common)",
 ["cse.cc","cse.h","cselib.cc","cselib.h","gcse-common.cc","gcse-common.h","gcse.h"], []),
("gcc-pass-gcse", "Global CSE & load/store motion (gcse, postreload-gcse, store-motion)",
 ["gcse.cc","postreload-gcse.cc","store-motion.cc","store-motion.h"], []),
("gcc-passes", "Pass manager & instances (passes.def, passes.cc, run-rtl-passes)",
 ["passes.cc","passes.h","pass_manager.h","tree-pass.h","run-rtl-passes.cc","run-rtl-passes.h",
  "passes.def"], []),
("gcc-dbgcnt", "Debug counters (dbgcnt)", ["dbgcnt.cc","dbgcnt.h","dbgcnt.def"], []),
("gcc-timevar", "Time-var accounting (timevar)", ["timevar.cc","timevar.h","timevar.def"], []),
("gcc-machmode", "Machine modes (machmode, mode-classes)",
 ["machmode.def","machmode.h","mode-classes.def"], []),
("gcc-stor-layout", "Storage layout (stor-layout)", ["stor-layout.cc","stor-layout.h"], []),
("gcc-stringpool", "String interning pool (stringpool)", ["stringpool.cc","stringpool.h"], []),
("gcc-bitmap", "Bitmap container (bitmap)", ["bitmap.cc","bitmap.h"], []),
("gcc-sbitmap", "Simple bitmap container (sbitmap)", ["sbitmap.cc","sbitmap.h"], []),
("gcc-sparseset", "Sparse set container (sparseset)", ["sparseset.cc","sparseset.h"], []),
("gcc-vec", "Vector containers (vec, rtx-vector-builder)",
 ["vec.cc","vec.h","rtx-vector-builder.cc","rtx-vector-builder.h","array-traits.h"], []),
("gcc-hash", "Hashing & lazy-map utilities (hash-table, hash-map/set, traits, inchash, md5, lazily-created)",
 ["hash-table.cc","hash-table.h","hash-map.h","hash-set.h","ordered-hash-map.h","hash-map-traits.h",
  "hash-traits.h","mem-stats-traits.h","inchash.cc","inchash.h","md5.cc","md5.h","lazily-created.h"], []),
("gcc-mem-stats", "Memory accounting (mem-stats)", ["mem-stats.cc","mem-stats.h"], []),
("gcc-statistics", "Pass statistics (statistics)", ["statistics.cc","statistics.h"], []),
("gcc-tristate", "Three-state logic (tristate)", ["tristate.cc","tristate.h"], []),
("gcc-sort", "Sorting helpers (sort)", ["sort.cc"], []),
("gcc-splay-tree", "Typed splay tree (typed-splay-tree, splay-tree-utils)",
 ["typed-splay-tree.cc","typed-splay-tree.h","splay-tree-utils.cc","splay-tree-utils.h","splay-tree-utils.tcc"], []),
("gcc-alloc-pool", "Allocation pool (alloc-pool, obstack-utils)",
 ["alloc-pool.cc","alloc-pool.h","auto-obstack.h","obstack-utils.h","align.h"], []),
("gcc-memory-block", "Memory block helper (memory-block)", ["memory-block.cc","memory-block.h"], []),
("gcc-wide-int", "Wide integer & real arithmetic (wide-int, double-int, fixed-value, dfp, real, poly-int)",
 ["wide-int.cc","wide-int.h","wide-int-print.cc","wide-int-print.h","wide-int-bitmask.h",
  "double-int.cc","double-int.h","fixed-value.cc","fixed-value.h","dfp.cc","dfp.h","real.cc","real.h",
  "realmpfr.cc","realmpfr.h","poly-int.h","poly-int-types.h","signop.h"], []),
("gcc-graph", "Graph containers & shortest paths (graph, digraph, graphds, et-forest, fibonacci)",
 ["graph.cc","graph.h","digraph.cc","digraph.h","graphds.cc","graphds.h","et-forest.cc","et-forest.h",
  "fibonacci_heap.cc","fibonacci_heap.h","graphviz.cc","graphviz.h","shortest-paths.h"], []),
("gcc-pretty-print", "Pretty-print engine (pretty-print*)",
 ["pretty-print.cc","pretty-print.h","pretty-print-aux.cc","pretty-print-aux.h",
  "pretty-print-format-impl.h","pretty-print-markup.h","pretty-print-urlifier.h",
  "color-macros.h","escaped_string.h","substring-locations.cc","substring-locations.h",
  "text-range-label.h","spellcheck.cc","spellcheck.h","spellcheck-tree.cc","spellcheck-tree.h"], []),
("gcc-xml", "XML output (xml)", ["xml.cc","xml.h","xml-printer.h"], []),
("gcc-json", "JSON reader/writer (json*)",
 ["json.cc","json.h","json-parsing.cc","json-parsing.h"], []),
("gcc-input", "Source input & line maps (input, line-map)",
 ["input.cc","input.h","line-map.cc","line-map.h"], []),
("gcc-context", "Compiler context & pub-sub (context, pub-sub)",
 ["context.cc","context.h","pub-sub.cc","pub-sub.h","channels.h"], []),
("gcc-plugin", "Plugin machinery (plugin)",
 ["plugin.cc","plugin.h","plugin.def","gcc-plugin.h","highlev-plugin-common.h"], []),
("gcc-params", "Parameters, limits & host support (params, hwint, host-*, intl, errors, system limits)",
 ["params.cc","params.h","hwint.cc","hwint.h","host-default.cc","host-ieee.cc","host-linux.cc",
  "intl.cc","intl.h","errors.cc","errors.h","warning-control.cc","warning-control.h","system.h",
  "tsystem.h","coretypes.h","glimits.h","gsyslimits.h","limitx.h","limity.h","version.h"], []),
("gcc-flags", "Compiler flags state (flag-types, flags)",
 ["flag-types.h","flags.h"], []),
("gcc-hooks", "Target hook tables & defaults (hooks, defaults, targhooks, target globals)",
 ["hooks.cc","hooks.h","defaults.h","targhooks.cc","targhooks.h","target-globals.cc","target-globals.h",
  "target.h","target.def","target-insns.def","target-def.h","targets-def.h","target-hooks-macros.h",
  "tm.h","tm-constrs.h","tm-preds.h","hosthooks.h","hosthooks-def.h","backend.h"], []),
("gcc-attr", "Attribute handling (attribs, attr-callback, builtin attrs/types defs, urlifier defs)",
 ["attribs.cc","attribs.h","attr-callback.cc","attr-callback.h","attr-fnspec.h","builtin-attrs.def",
  "builtin-types.def","attr-urls.def","gcc-urlifier.def","sarif-spec-urls.def","cif-code.def",
  "gcov-counter.def"], []),
("gcc-langhooks", "Language hook defaults (langhooks)",
 ["langhooks.cc","langhooks.h","langhooks-def.h"], []),
("gcc-incpath", "Include path handling (incpath, cppdefault)",
 ["incpath.cc","incpath.h","cppdefault.cc","cppdefault.h"], []),
("gcc-file-find", "Source file lookup (file-find, godump, prefix)",
 ["file-find.cc","file-find.h","file-prefix-map.cc","file-prefix-map.h","godump.cc","godump.h",
  "prefix.cc","prefix.h"], []),
("gcc-pex", "Process execution (pex)", ["pex.cc","pex.h"], []),
("gcc-lockfile", "Lock file handling (lockfile)", ["lockfile.cc","lockfile.h"], []),
("gcc-ggc", "GC for GCC (ggc-*)",
 ["ggc-common.cc","ggc-none.cc","ggc-page.cc","ggc.h","ggc-internal.h"], []),
("gcc-selftest", "Compiler selftests (ENABLE_CHECKING-gated)",
 ["selftest.cc","selftest.h","selftest-arch.cc","selftest-arch.h","selftest-diagnostic.cc",
  "selftest-diagnostic.h","selftest-eh.cc","selftest-eh.h","selftest-json.cc","selftest-json.h",
  "selftest-rtl.cc","selftest-rtl.h","selftest-tree.cc","selftest-tree.h","selftest-xml.h",
  "selftest-run-tests.cc","function-tests.cc","function-tests.h",
  "hash-map-tests.cc","hash-set-tests.cc","ordered-hash-map-tests.cc","fp-test.cc","fp-test.h",
  "gimple-range-tests.cc","ggc-tests.cc"], []),
]

# diagnostics extension files for the EXISTING gcc-diagnostics component
DIAG_EXT = [
 "diagnostic-context-rich-location.cc","diagnostic-context-rich-location.h",
 "diagnostic-global-context.cc","diagnostic.h","diagnostic-core.h",
 "diagnostic-highlight-colors.h","dump-context.h","dumpfile.cc","dumpfile.h",
 "gcc-attribute-urlifier.cc","gcc-diagnostic-spec.cc","gcc-diagnostic-spec.h",
 "gcc-rich-location.cc","gcc-rich-location.h","gcc-urlifier.cc","gcc-urlifier.h",
 "json-diagnostic.cc","json-diagnostic.h","libgdiagnostics.cc","libgdiagnostics.h",
 "libgdiagnostics++.h","libgdiagnostics-private.h","libgdiagnostics.map",
 "libsarifreplay.cc","libsarifreplay.h","sarif-replay.cc",
 "simple-diagnostic-path.cc","simple-diagnostic-path.h",
 "tree-diagnostic.cc","tree-diagnostic.h","tree-diagnostic-cfg.cc",
 "tree-diagnostic-client-data-hooks.cc","tree-diagnostic-sink-extensions.h",
 "tree-dump.cc","tree-dump.h","tree-logical-location.cc","tree-logical-location.h",
]

# RTL-SSA header belongs with the existing gcc-rtl-ssa dir component
RTL_SSA_EXT = ["rtl-ssa.h"]


def stem(f):
    return f.split(".")[0]


def build_assignment(allfiles):
    assigned = {}
    for name, desc, exact, prefixes in MAP:
        for f in allfiles:
            if f in assigned:
                continue
            if f in exact or any(f.startswith(p) for p in prefixes):
                assigned[f] = name
    # sibling pass (same stem)
    by_stem = {}
    for f in allfiles:
        by_stem.setdefault(stem(f), []).append(f)
    for _ in range(3):
        for f in list(assigned):
            for sib in by_stem[stem(f)]:
                if sib not in assigned:
                    assigned[sib] = assigned[f]
    # diagnostics + rtl-ssa extensions
    for f in DIAG_EXT:
        if f in allfiles:
            assigned[f] = "__diag__"
    for f in RTL_SSA_EXT:
        if f in allfiles:
            assigned[f] = "__rtlssa__"
    return assigned


def main():
    allfiles = sorted(f for f in os.listdir(GCC) if os.path.isfile(os.path.join(GCC, f)))
    assigned = build_assignment(allfiles)
    un = [f for f in allfiles if f not in assigned]
    groups = {}
    for name, desc, exact, prefixes in MAP:
        groups[name] = sorted(f for f in allfiles if assigned.get(f) == name)
    if "--audit" in sys.argv:
        print(f"assigned: {len(assigned)}  unassigned: {len(un)}")
        for name in groups:
            if groups[name]:
                print(f"{len(groups[name]):4d}  {name}")
        print("--- UNASSIGNED ---")
        for f in un:
            print(" ", f)
        return 0
    if un:
        print("UNASSIGNED — abort:")
        for f in un:
            print(" ", f)
        return 1

    import yaml
    facts_path = os.path.join(FAMILY, "facts.yaml")
    facts = yaml.safe_load(open(facts_path))
    comps = facts.setdefault("components", {})
    for name, desc, exact, prefixes in MAP:
        files = groups[name]
        if not files:
            continue
        comps[name] = {
            "kind": "data", "subdir": "gcc", "extract_paths": ["gcc/" + f for f in files],
            "binaries": [], "include_subdirs": [], "lib_subdirs": [], "libs": [], "virtual_files": [],
        }
    diag = comps.get("gcc-diagnostics")
    if diag:
        for f in sorted(f for f in allfiles if assigned.get(f) == "__diag__"):
            p = "gcc/" + f
            if p not in diag["extract_paths"]:
                diag["extract_paths"].append(p)
    rs = comps.get("gcc-rtl-ssa")
    if rs:
        for f in sorted(f for f in allfiles if assigned.get(f) == "__rtlssa__"):
            p = "gcc/" + f
            if p not in rs["extract_paths"]:
                rs["extract_paths"].append(p)
    with open(facts_path, "w") as fh:
        yaml.safe_dump(facts, fh, sort_keys=False, allow_unicode=True, width=400)
    print(f"facts.yaml: {len(comps)} components total")

    features_tmpl = """\
schema: 2
port: ports/gcc--gnu/{name}
version: "16.2.0"
version_range: "10.0.0..19.99.99"
license: "GPL-3.0-or-later WITH GCC-exception-3.1"
description: "GNU GCC 16.2.0 functional atom: {desc}"
abi_surface: tool
compat_ring: 0
exports_link_artifacts: false
default_mode: source
modes:
  source:
    scope: store
    portable: true
    mutates_host: false
    source:
      url: "{url}"
      sha256: "{sha}"
    build_dependencies:
      - "plugins/systems/cc[bootstrap]"
      - "plugins/acquire/http-tar"
    consume_dependencies: []
    runtime_dependencies: []
features: {{}}
"""
    build_lua = 'return load_local("../_common.lua").component()\n'
    use_lua = open(os.path.join(FAMILY, "libiberty", "use.lua")).read()
    n = 0
    for name, desc, exact, prefixes in MAP:
        if not groups[name]:
            continue
        d = os.path.join(FAMILY, name)
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, "features.yaml"), "w").write(
            features_tmpl.format(name=name, desc=desc, url=SRC_URL, sha=SRC_SHA))
        open(os.path.join(d, "build.lua"), "w").write(build_lua)
        open(os.path.join(d, "use.lua"), "w").write(use_lua)
        n += 1
    print(f"atom dirs written: {n}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
