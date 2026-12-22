# cb.sh <paint size> piece... : bake cellar pieces two at a time into $TOWN_OUT
cd "$(dirname "$0")"; r=$1; shift; printf '%s\n' "$@" | xargs -P${J:-2} -I{} sh -c "NUMBA_NUM_THREADS=2 python3 cellar.py {} $r 2>&1 | grep -hE 'DONE|Error|EMPTY' | sed 's/^/{} /'"
