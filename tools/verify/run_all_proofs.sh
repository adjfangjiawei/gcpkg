#!/bin/bash
# 46 proof 全量回归驱动（⑥ gcc--gnu 残余组件清查整改线收官审计固化件）
#
# 用法: bash tools/verify/run_all_proofs.sh
# 依赖:
#   - gcc 源树解于 /tmp/gccsrc/gcc-src（symlink 至 .granularity/gccsrc/gcc-src）
#   - /home/user/work/flatbuild/shim 全局桩面（gcc_flat_buildcheck.py 役产物，
#     各役桩面超集；各 proof 经 GCPKG_SHIM_REANCHOR/SYNC_GLOBAL 重锚至各自
#     work/shim，全局桩面仅作超集供体）
#   - /tmp/lbt_upstream = git clone https://github.com/ianlancetaylor/libbacktrace.git
#     （libbacktrace 判据：ports/libbacktrace--ianlancetaylor/patches/{dwarf,elf}.yaml
#     锚定 call_callback 等上游形，gcc-16.2.0 内嵌版无此面——上游 master 实跑）
# 判据: 46/46 rc=0 且输出含 PROOF OK——结果落 /tmp/regress_final_results.txt
cd "$(dirname "$0")/../.." || exit 1
GSRC=/tmp/gccsrc/gcc-src
RESULTS=/tmp/regress_final_results.txt
: > $RESULTS
for p in tools/verify/*_split_proof.py; do
  n=$(basename $p _split_proof.py)
  if [ "$n" = "libbacktrace" ]; then
    rm -rf /tmp/rf_reg_$n
    timeout 1700 python3 $p /tmp/lbt_upstream ports/libbacktrace--ianlancetaylor/patches /tmp/rf_reg_$n > /tmp/rf_out_$n.txt 2>&1
  elif grep -q "sys.argv\[1\]" $p; then
    W=/tmp/rf_reg_$n
    rm -rf $W
    timeout 1700 python3 $p $GSRC $W > /tmp/rf_out_$n.txt 2>&1
  else
    timeout 1700 python3 $p > /tmp/rf_out_$n.txt 2>&1
  fi
  rc=$?
  line=$(grep -E "PROOF OK|SMOKE OK|FAIL|ok [0-9]+/" /tmp/rf_out_$n.txt | tail -1)
  echo "$n rc=$rc :: $line" >> $RESULTS
  echo "done $n rc=$rc"
done
echo "ALL DONE" >> $RESULTS
