# the light set for browsers: every piece again from the same source, fewer triangles, half the paint. TOWN_OUT = work folder
cd "$(dirname "$0")"; export RAYS=24 NUMBA_NUM_THREADS=2
c(){ LOWF=$2 LOWRES=$3 python3 cellar.py $1 $3; }; h(){ LOWF=$2 LOWRES=$3 python3 held.py $1 $3; }; f(){ LOWF=$2 LOWRES=$3 python3 hands.py $1 $3; }; b(){ LOWF=$3 LOWRES=$4 python3 $1.py $2 $4 && LOWF=$3 python3 skin.py $2; }; d(){ LOWF=$2 LOWRES=$3 python3 drown.py $1 $3; }; l(){ LOWF=$2 LOWRES=$3 python3 bard.py $1 $3; }
export -f c h f b d l
cat <<J | xargs -P2 -I{} bash -c "{} 2>&1 | grep -E 'DONE|rror|EMPTY|skinned'"
c wall0 .40 512
c wall1 .28 512
ROUND=.42 c wall2 .26 512
c floor0 .35 512
c floor1 .35 512
c grate .4 256
c ceiling .5 512
c pillar0 .6 512
c pillar1 .25 512
c doorway .35 512
c door .6 512
c trunk .35 256
c trunk_lid .6 256
c tokens .4 128
c barrels .5 256
c barrelstack .35 512
c keg .45 256
c table .5 256
c stool .6 128
c crates .35 512
ROUND=.34 c shelves .20 512
c rubble .30 256
c stairs .6 512
c banner .4 512
c curtain .25 512
c lamp .45 256
c candles .35 128
c lutecase .5 256
c oars .5 256
c keyring .4 128
f knight .45 512
f mage .45 512
f rogue .45 512
f barbarian .42 512
f bard .42 512
h p_sword .5 512
h p_rapier .5 512
h p_staff .40 512
h p_axe .42 512
h p_knife .6 256
h p_blade .6 256
h p_lamp .55 256
h p_key .6 256
d candela .4 256
l lute1 .5 256
b bard bard .27 1024
b drown guest .42 1024
b drown footman .38 1024
J
echo LOWFIN
