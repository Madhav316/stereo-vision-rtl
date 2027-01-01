set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
echo "Tests and reports in $tmp"
cp -r stereo-m1 *.sv *.inc *.cpp *.py *.sh "$tmp/"
cd "$tmp"
case ${1:-all} in
  all) bash proof.sh; bash sim.sh; bash map.sh ;;
  proof|sim|map) bash "$1.sh" ;;
  *) echo 'Usage: bash run.sh [proof|sim|map|all]'; exit 2 ;;
esac
