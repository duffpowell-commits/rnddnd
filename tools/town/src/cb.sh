# cb.sh res piece... : bake cellar pieces two at a time
cd /home/user/work/src; r=$1; shift; printf '%s\n' "$@" | xargs -P${J:-2} -I{} sh -c "NUMBA_NUM_THREADS=2 python3 cellar.py {} $r > ../out/lc_{} 2>&1; grep -hE 'DONE|Error|EMPTY' ../out/lc_{} | sed 's/^/{} /'"
